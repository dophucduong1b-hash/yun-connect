import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('vi'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'YunConnect'**
  String get appTitle;

  /// No description provided for @tabReceive.
  ///
  /// In en, this message translates to:
  /// **'Receive'**
  String get tabReceive;

  /// No description provided for @tabSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get tabSend;

  /// No description provided for @tabHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get tabHistory;

  /// No description provided for @tabSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get tabSettings;

  /// No description provided for @shortCode.
  ///
  /// In en, this message translates to:
  /// **'Short code'**
  String get shortCode;

  /// No description provided for @statusOn.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get statusOn;

  /// No description provided for @statusOff.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get statusOff;

  /// No description provided for @statusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get statusError;

  /// No description provided for @serverPortHint.
  ///
  /// In en, this message translates to:
  /// **'Port {port} is busy or blocked.'**
  String serverPortHint(int port);

  /// No description provided for @noNetwork.
  ///
  /// In en, this message translates to:
  /// **'No LAN/Wi-Fi'**
  String get noNetwork;

  /// No description provided for @fingerprintLabel.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint (SHA-256)'**
  String get fingerprintLabel;

  /// No description provided for @deviceInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'Device & Security'**
  String get deviceInfoTitle;

  /// No description provided for @ipAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'IP address'**
  String get ipAddressLabel;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @enterIp.
  ///
  /// In en, this message translates to:
  /// **'Enter IP'**
  String get enterIp;

  /// No description provided for @scanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning...'**
  String get scanning;

  /// No description provided for @noDevicesFound.
  ///
  /// In en, this message translates to:
  /// **'No devices found'**
  String get noDevicesFound;

  /// No description provided for @noDevicesHint.
  ///
  /// In en, this message translates to:
  /// **'Same Wi-Fi? Try entering IP'**
  String get noDevicesHint;

  /// No description provided for @enterIpTitle.
  ///
  /// In en, this message translates to:
  /// **'Add device'**
  String get enterIpTitle;

  /// No description provided for @enterIpLabel.
  ///
  /// In en, this message translates to:
  /// **'IP or IP:port'**
  String get enterIpLabel;

  /// No description provided for @invalidIp.
  ///
  /// In en, this message translates to:
  /// **'Invalid IP or port'**
  String get invalidIp;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get connecting;

  /// No description provided for @deviceAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {alias}'**
  String deviceAdded(String alias);

  /// No description provided for @deviceUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Device unreachable'**
  String get deviceUnreachable;

  /// No description provided for @fingerprintMismatch.
  ///
  /// In en, this message translates to:
  /// **'Certificate fingerprint mismatch!'**
  String get fingerprintMismatch;

  /// No description provided for @sourceMulticast.
  ///
  /// In en, this message translates to:
  /// **'Multicast'**
  String get sourceMulticast;

  /// No description provided for @sourceScan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get sourceScan;

  /// No description provided for @sourceManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get sourceManual;

  /// No description provided for @stage2Notice.
  ///
  /// In en, this message translates to:
  /// **'File transfer ready.'**
  String get stage2Notice;

  /// No description provided for @aliasSetting.
  ///
  /// In en, this message translates to:
  /// **'Device name'**
  String get aliasSetting;

  /// No description provided for @editAlias.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get editAlias;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @aliasSaved.
  ///
  /// In en, this message translates to:
  /// **'Device name saved'**
  String get aliasSaved;

  /// No description provided for @aliasValidation.
  ///
  /// In en, this message translates to:
  /// **'1 to 64 characters required.'**
  String get aliasValidation;

  /// No description provided for @portLabel.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get portLabel;

  /// No description provided for @securityLabel.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get securityLabel;

  /// No description provided for @securityValue.
  ///
  /// In en, this message translates to:
  /// **'Offline · HTTPS'**
  String get securityValue;

  /// No description provided for @loadingIdentity.
  ///
  /// In en, this message translates to:
  /// **'Preparing certificate...'**
  String get loadingIdentity;

  /// No description provided for @identityError.
  ///
  /// In en, this message translates to:
  /// **'Certificate error'**
  String get identityError;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @pickFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get pickFiles;

  /// No description provided for @pickFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get pickFolder;

  /// No description provided for @pickText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get pickText;

  /// No description provided for @pickLink.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get pickLink;

  /// No description provided for @pickClipboard.
  ///
  /// In en, this message translates to:
  /// **'Clipboard'**
  String get pickClipboard;

  /// No description provided for @clipboardEmpty.
  ///
  /// In en, this message translates to:
  /// **'Clipboard is empty'**
  String get clipboardEmpty;

  /// No description provided for @addedToQueue.
  ///
  /// In en, this message translates to:
  /// **'Added — tap a device to send'**
  String get addedToQueue;

  /// No description provided for @itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String itemsCount(int count);

  /// No description provided for @moreDevices.
  ///
  /// In en, this message translates to:
  /// **'+{count} more devices'**
  String moreDevices(int count);

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @sendTextTitle.
  ///
  /// In en, this message translates to:
  /// **'Send text'**
  String get sendTextTitle;

  /// No description provided for @sendTextHint.
  ///
  /// In en, this message translates to:
  /// **'Enter or paste text'**
  String get sendTextHint;

  /// No description provided for @sendLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Send link'**
  String get sendLinkTitle;

  /// No description provided for @sendLinkHint.
  ///
  /// In en, this message translates to:
  /// **'https://example.com'**
  String get sendLinkHint;

  /// No description provided for @invalidLink.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid link'**
  String get invalidLink;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @sendNow.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get sendNow;

  /// No description provided for @sendTo.
  ///
  /// In en, this message translates to:
  /// **'Send to {alias}'**
  String sendTo(String alias);

  /// No description provided for @incomingTransfer.
  ///
  /// In en, this message translates to:
  /// **'Incoming'**
  String get incomingTransfer;

  /// No description provided for @accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get accept;

  /// No description provided for @decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get decline;

  /// No description provided for @waitingApproval.
  ///
  /// In en, this message translates to:
  /// **'Waiting for acceptance...'**
  String get waitingApproval;

  /// No description provided for @sending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get sending;

  /// No description provided for @receiving.
  ///
  /// In en, this message translates to:
  /// **'Receiving'**
  String get receiving;

  /// No description provided for @transferCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get transferCompleted;

  /// No description provided for @transferDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get transferDeclined;

  /// No description provided for @transferCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get transferCancelled;

  /// No description provided for @transferFailed.
  ///
  /// In en, this message translates to:
  /// **'Transfer failed'**
  String get transferFailed;

  /// No description provided for @savedToDownloads.
  ///
  /// In en, this message translates to:
  /// **'Saved to Download/YunConnect'**
  String get savedToDownloads;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @receivedText.
  ///
  /// In en, this message translates to:
  /// **'Received text'**
  String get receivedText;

  /// No description provided for @folderEmpty.
  ///
  /// In en, this message translates to:
  /// **'Folder is empty'**
  String get folderEmpty;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No transfers yet'**
  String get historyEmpty;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get filterReceived;

  /// No description provided for @filterSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get filterSent;

  /// No description provided for @clearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get clearHistory;

  /// No description provided for @clearHistoryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete all local transfer history?'**
  String get clearHistoryConfirm;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get justNow;

  /// No description provided for @minutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}m ago'**
  String minutesAgo(int count);

  /// No description provided for @hoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}h ago'**
  String hoursAgo(int count);

  /// No description provided for @readyToReceive.
  ///
  /// In en, this message translates to:
  /// **'Ready to receive'**
  String get readyToReceive;

  /// No description provided for @receiveAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get receiveAccept;

  /// No description provided for @saveFolder.
  ///
  /// In en, this message translates to:
  /// **'Save folder'**
  String get saveFolder;

  /// No description provided for @autoAccept.
  ///
  /// In en, this message translates to:
  /// **'Auto accept'**
  String get autoAccept;

  /// No description provided for @visibleOnNetwork.
  ///
  /// In en, this message translates to:
  /// **'Visible on network'**
  String get visibleOnNetwork;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @themeAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get themeAuto;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @sendingPanel.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get sendingPanel;

  /// No description provided for @waitingStatus.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get waitingStatus;

  /// No description provided for @openFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get openFolder;

  /// No description provided for @clipboardPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Select from Clipboard'**
  String get clipboardPickerTitle;

  /// No description provided for @clipboardPasteHint.
  ///
  /// In en, this message translates to:
  /// **'Tap here to paste from keyboard or system clipboard'**
  String get clipboardPasteHint;

  /// No description provided for @clipboardCurrentTag.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get clipboardCurrentTag;

  /// No description provided for @clipboardSelectPrompt.
  ///
  /// In en, this message translates to:
  /// **'Select one or more items below to send:'**
  String get clipboardSelectPrompt;

  /// No description provided for @openWinClipboard.
  ///
  /// In en, this message translates to:
  /// **'Open Clipboard (Win+V)'**
  String get openWinClipboard;

  /// No description provided for @dropFilesHint.
  ///
  /// In en, this message translates to:
  /// **'Drop file or multiple files here to send'**
  String get dropFilesHint;

  /// No description provided for @droppedAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {count} items — tap a device to send'**
  String droppedAdded(int count);

  /// No description provided for @resetDefaultFolder.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get resetDefaultFolder;

  /// No description provided for @pickCustomFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get pickCustomFolder;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @sandboxClipboardHint.
  ///
  /// In en, this message translates to:
  /// **'File is outside macOS sandbox access — drag & drop it into the app or use Files'**
  String get sandboxClipboardHint;

  /// No description provided for @quickShareLabel.
  ///
  /// In en, this message translates to:
  /// **'Android Quick Share'**
  String get quickShareLabel;

  /// No description provided for @quickShareDesc.
  ///
  /// In en, this message translates to:
  /// **'Receive directly from Android Quick Share'**
  String get quickShareDesc;

  /// No description provided for @webDropLabel.
  ///
  /// In en, this message translates to:
  /// **'Web Drop (QR)'**
  String get webDropLabel;

  /// No description provided for @webDropDesc.
  ///
  /// In en, this message translates to:
  /// **'Receive from iPhone/Mac Safari without installing an app'**
  String get webDropDesc;

  /// No description provided for @webDropTitle.
  ///
  /// In en, this message translates to:
  /// **'Web Drop · Scan QR'**
  String get webDropTitle;

  /// No description provided for @webDropSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open on iPhone, Mac, or any browser on the same Wi-Fi to send files or text:'**
  String get webDropSubtitle;

  /// No description provided for @pinCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get pinCodeLabel;

  /// No description provided for @shareAirDrop.
  ///
  /// In en, this message translates to:
  /// **'AirDrop'**
  String get shareAirDrop;

  /// No description provided for @rustEngineActive.
  ///
  /// In en, this message translates to:
  /// **'Rust High-Speed Core'**
  String get rustEngineActive;

  /// No description provided for @dartEngineActive.
  ///
  /// In en, this message translates to:
  /// **'Standard Dart Core'**
  String get dartEngineActive;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
