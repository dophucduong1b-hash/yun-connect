#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <windows.h>

#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return std::string();
  int size_needed = ::WideCharToMultiByte(
      CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
      nullptr, 0, nullptr, nullptr);
  if (size_needed <= 0) return std::string();
  std::string utf8(static_cast<size_t>(size_needed), '\0');
  ::WideCharToMultiByte(
      CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
      utf8.data(), size_needed, nullptr, nullptr);
  return utf8;
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int size_needed = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (size_needed <= 0) return std::wstring();
  std::wstring wide(static_cast<size_t>(size_needed), L'\0');
  ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
      wide.data(), size_needed);
  return wide;
}

std::vector<std::string> ExtractDropPaths(HDROP hdrop) {
  std::vector<std::string> paths;
  if (hdrop == nullptr) return paths;
  const UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
  paths.reserve(count);
  for (UINT i = 0; i < count; ++i) {
    const UINT len = ::DragQueryFileW(hdrop, i, nullptr, 0);
    if (len > 0) {
      std::wstring buffer(static_cast<size_t>(len) + 1, L'\0');
      if (::DragQueryFileW(hdrop, i, buffer.data(), len + 1) > 0) {
        buffer.resize(len);
        paths.push_back(WideToUtf8(buffer));
      }
    }
  }
  return paths;
}

std::vector<std::string> OpenNativeFileDialog(HWND owner, bool pick_folder) {
  std::vector<std::string> paths;
  IFileOpenDialog* dialog = nullptr;
  HRESULT hr = ::CoCreateInstance(
      CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER,
      IID_PPV_ARGS(&dialog));
  if (FAILED(hr) || dialog == nullptr) {
    return paths;
  }

  DWORD options = 0;
  if (SUCCEEDED(dialog->GetOptions(&options))) {
    options |= FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST;
    if (pick_folder) {
      options |= FOS_PICKFOLDERS;
    } else {
      options |= FOS_ALLOWMULTISELECT | FOS_FILEMUSTEXIST;
    }
    dialog->SetOptions(options);
  }

  hr = dialog->Show(owner);
  if (SUCCEEDED(hr)) {
    if (pick_folder) {
      IShellItem* item = nullptr;
      if (SUCCEEDED(dialog->GetResult(&item)) && item != nullptr) {
        PWSTR psz_path = nullptr;
        if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &psz_path)) &&
            psz_path != nullptr) {
          paths.push_back(WideToUtf8(psz_path));
          ::CoTaskMemFree(psz_path);
        }
        item->Release();
      }
    } else {
      IShellItemArray* items = nullptr;
      if (SUCCEEDED(dialog->GetResults(&items)) && items != nullptr) {
        DWORD count = 0;
        if (SUCCEEDED(items->GetCount(&count))) {
          for (DWORD i = 0; i < count; ++i) {
            IShellItem* item = nullptr;
            if (SUCCEEDED(items->GetItemAt(i, &item)) && item != nullptr) {
              PWSTR psz_path = nullptr;
              if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &psz_path)) &&
                  psz_path != nullptr) {
                paths.push_back(WideToUtf8(psz_path));
                ::CoTaskMemFree(psz_path);
              }
              item->Release();
            }
          }
        }
        items->Release();
      }
    }
  }

  dialog->Release();
  return paths;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  RegisterFileChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  ::DragAcceptFiles(GetHandle(), TRUE);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::RegisterFileChannel() {
  file_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(),
      "yun_connect/files",
      &flutter::StandardMethodCodec::GetInstance());

  file_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const std::string& method = call.method_name();
        if (method == "pickFiles" || method == "pickFolder") {
          const bool pick_folder = (method == "pickFolder");
          auto selected = OpenNativeFileDialog(GetHandle(), pick_folder);
          flutter::EncodableList list;
          list.reserve(selected.size());
          for (const auto& path : selected) {
            list.emplace_back(path);
          }
          result->Success(flutter::EncodableValue(list));
        } else if (method == "readClipboard") {
          flutter::EncodableList files;
          std::string text;
          if (::OpenClipboard(GetHandle())) {
            bool has_file_drop = false;
            if (::IsClipboardFormatAvailable(CF_HDROP)) {
              HANDLE hdrop_handle = ::GetClipboardData(CF_HDROP);
              if (hdrop_handle != nullptr) {
                HDROP hdrop = static_cast<HDROP>(::GlobalLock(hdrop_handle));
                if (hdrop != nullptr) {
                  for (const auto& path : ExtractDropPaths(hdrop)) {
                    files.emplace_back(path);
                    has_file_drop = true;
                  }
                  ::GlobalUnlock(hdrop_handle);
                }
              }
            }
            if (!has_file_drop && ::IsClipboardFormatAvailable(CF_DIB)) {
              HANDLE hdib = ::GetClipboardData(CF_DIB);
              if (hdib != nullptr) {
                const SIZE_T dib_size = ::GlobalSize(hdib);
                const void* dib_ptr = ::GlobalLock(hdib);
                if (dib_ptr != nullptr &&
                    dib_size > sizeof(BITMAPINFOHEADER)) {
                  const BITMAPINFOHEADER* bih =
                      static_cast<const BITMAPINFOHEADER*>(dib_ptr);
                  DWORD palette_entries = bih->biClrUsed;
                  if (palette_entries == 0 && bih->biBitCount <= 8) {
                    palette_entries = 1u << bih->biBitCount;
                  }
                  BITMAPFILEHEADER bfh = {};
                  bfh.bfType = 0x4D42;
                  bfh.bfSize = static_cast<DWORD>(
                      sizeof(BITMAPFILEHEADER) + dib_size);
                  bfh.bfOffBits = static_cast<DWORD>(
                      sizeof(BITMAPFILEHEADER) + bih->biSize +
                      palette_entries * sizeof(RGBQUAD));

                  wchar_t temp_dir[MAX_PATH] = {};
                  if (::GetTempPathW(MAX_PATH, temp_dir) > 0) {
                    const std::wstring bmp_path =
                        std::wstring(temp_dir) + L"yunconnect_clipboard_" +
                        std::to_wstring(::GetTickCount64()) + L".bmp";
                    HANDLE hfile = ::CreateFileW(
                        bmp_path.c_str(), GENERIC_WRITE, 0, nullptr,
                        CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
                    if (hfile != INVALID_HANDLE_VALUE) {
                      DWORD written = 0;
                      ::WriteFile(hfile, &bfh, sizeof(bfh), &written, nullptr);
                      ::WriteFile(hfile, dib_ptr, static_cast<DWORD>(dib_size),
                                  &written, nullptr);
                      ::CloseHandle(hfile);
                      files.emplace_back(WideToUtf8(bmp_path));
                    }
                  }
                }
                if (dib_ptr != nullptr) {
                  ::GlobalUnlock(hdib);
                }
              }
            }
            if (::IsClipboardFormatAvailable(CF_UNICODETEXT)) {
              HANDLE htext = ::GetClipboardData(CF_UNICODETEXT);
              if (htext != nullptr) {
                const wchar_t* wstr =
                    static_cast<const wchar_t*>(::GlobalLock(htext));
                if (wstr != nullptr) {
                  text = WideToUtf8(std::wstring(wstr));
                  ::GlobalUnlock(htext);
                }
              }
            }
            ::CloseClipboard();
          }
          flutter::EncodableMap map;
          map[flutter::EncodableValue("files")] =
              flutter::EncodableValue(std::move(files));
          map[flutter::EncodableValue("text")] =
              flutter::EncodableValue(std::move(text));
          result->Success(flutter::EncodableValue(std::move(map)));
        } else if (method == "triggerWindowsClipboardHistory") {
          INPUT inputs[4] = {};
          inputs[0].type = INPUT_KEYBOARD;
          inputs[0].ki.wVk = VK_LWIN;
          inputs[1].type = INPUT_KEYBOARD;
          inputs[1].ki.wVk = 'V';
          inputs[2].type = INPUT_KEYBOARD;
          inputs[2].ki.wVk = 'V';
          inputs[2].ki.dwFlags = KEYEVENTF_KEYUP;
          inputs[3].type = INPUT_KEYBOARD;
          inputs[3].ki.wVk = VK_LWIN;
          inputs[3].ki.dwFlags = KEYEVENTF_KEYUP;
          ::SendInput(4, inputs, sizeof(INPUT));
          result->Success(flutter::EncodableValue(true));
        } else if (method == "openFolder") {
          std::string path_utf8;
          if (call.arguments() != nullptr &&
              std::holds_alternative<flutter::EncodableMap>(*call.arguments())) {
            const auto& args =
                std::get<flutter::EncodableMap>(*call.arguments());
            auto it = args.find(flutter::EncodableValue("path"));
            if (it != args.end() &&
                std::holds_alternative<std::string>(it->second)) {
              path_utf8 = std::get<std::string>(it->second);
            }
          }
          if (!path_utf8.empty()) {
            const std::wstring wpath = Utf8ToWide(path_utf8);
            const DWORD attrs = ::GetFileAttributesW(wpath.c_str());
            if (attrs != INVALID_FILE_ATTRIBUTES &&
                (attrs & FILE_ATTRIBUTE_DIRECTORY) == 0) {
              const std::wstring select_arg = L"/select,\"" + wpath + L"\"";
              ::ShellExecuteW(GetHandle(), L"open", L"explorer.exe",
                              select_arg.c_str(), nullptr, SW_SHOWNORMAL);
            } else {
              ::ShellExecuteW(GetHandle(), L"open", wpath.c_str(), nullptr,
                              nullptr, SW_SHOWNORMAL);
            }
          }
          result->Success(flutter::EncodableValue(true));
        } else if (method == "setWindowTheme") {
          std::string mode = "system";
          if (call.arguments() != nullptr &&
              std::holds_alternative<std::string>(*call.arguments())) {
            mode = std::get<std::string>(*call.arguments());
          }
          BOOL use_dark = FALSE;
          if (mode == "dark") {
            use_dark = TRUE;
          } else if (mode == "system") {
            DWORD apps_light = 1;
            DWORD size = sizeof(apps_light);
            if (::RegGetValueW(
                    HKEY_CURRENT_USER,
                    L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
                    L"AppsUseLightTheme",
                    RRF_RT_REG_DWORD,
                    nullptr,
                    &apps_light,
                    &size) == ERROR_SUCCESS) {
              use_dark = (apps_light == 0) ? TRUE : FALSE;
            }
          }
          const DWORD DWMWA_IMMERSIVE_DARK = 20;
          ::DwmSetWindowAttribute(GetHandle(), DWMWA_IMMERSIVE_DARK,
                                  &use_dark, sizeof(use_dark));
          result->Success(flutter::EncodableValue(true));
        } else if (method == "clearStaging") {
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
}

void FlutterWindow::OnDestroy() {
  file_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_DROPFILES: {
      HDROP hdrop = reinterpret_cast<HDROP>(wparam);
      const auto dropped = ExtractDropPaths(hdrop);
      ::DragFinish(hdrop);
      if (!dropped.empty() && file_channel_) {
        flutter::EncodableList list;
        list.reserve(dropped.size());
        for (const auto& path : dropped) {
          list.emplace_back(path);
        }
        file_channel_->InvokeMethod(
            "onFilesDropped",
            std::make_unique<flutter::EncodableValue>(std::move(list)));
      }
      return 0;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
