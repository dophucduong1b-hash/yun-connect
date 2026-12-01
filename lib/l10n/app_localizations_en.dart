// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'YunConnect';

  @override
  String get tabReceive => 'Receive';

  @override
  String get tabSend => 'Send';

  @override
  String get tabHistory => 'History';

  @override
  String get tabSettings => 'Settings';

  @override
  String get shortCode => 'Short code';

  @override
  String get statusOn => 'Running';

  @override
  String get statusOff => 'Stopped';

  @override
  String get statusError => 'Error';

  @override
  String serverPortHint(int port) {
    return 'Port $port is busy or blocked.';
  }

  @override
  String get noNetwork => 'No LAN/Wi-Fi';

  @override
  String get fingerprintLabel => 'Fingerprint (SHA-256)';

  @override
  String get deviceInfoTitle => 'Device & Security';

  @override
  String get ipAddressLabel => 'IP address';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get paste => 'Paste';

  @override
  String get close => 'Close';

  @override
  String get refresh => 'Refresh';

  @override
  String get enterIp => 'Enter IP';

  @override
  String get scanning => 'Scanning...';

  @override
  String get noDevicesFound => 'No devices found';

  @override
  String get noDevicesHint => 'Same Wi-Fi? Try entering IP';

  @override
  String get enterIpTitle => 'Add device';

  @override
  String get enterIpLabel => 'IP or IP:port';

  @override
  String get invalidIp => 'Invalid IP or port';

  @override
  String get cancel => 'Cancel';

  @override
  String get connect => 'Connect';

  @override
  String get connecting => 'Connecting...';

  @override
  String deviceAdded(String alias) {
    return 'Added $alias';
  }

  @override
  String get deviceUnreachable => 'Device unreachable';

  @override
  String get fingerprintMismatch => 'Certificate fingerprint mismatch!';

  @override
  String get sourceMulticast => 'Multicast';

  @override
  String get sourceScan => 'Scan';

  @override
  String get sourceManual => 'Manual';

  @override
  String get stage2Notice => 'File transfer ready.';

  @override
  String get aliasSetting => 'Device name';

  @override
  String get editAlias => 'Rename';

  @override
  String get save => 'Save';

  @override
  String get aliasSaved => 'Device name saved';

  @override
  String get aliasValidation => '1 to 64 characters required.';

  @override
  String get portLabel => 'Port';

  @override
  String get securityLabel => 'Security';

  @override
  String get securityValue => 'Offline · HTTPS';

  @override
  String get loadingIdentity => 'Preparing certificate...';

  @override
  String get identityError => 'Certificate error';

  @override
  String get retry => 'Retry';

  @override
  String get pickFiles => 'Files';

  @override
  String get pickFolder => 'Folder';

  @override
  String get pickText => 'Text';

  @override
  String get pickLink => 'Link';

  @override
  String get pickClipboard => 'Clipboard';

  @override
  String get clipboardEmpty => 'Clipboard is empty';

  @override
  String get addedToQueue => 'Added — tap a device to send';

  @override
  String itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String moreDevices(int count) {
    return '+$count more devices';
  }

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get clear => 'Clear';

  @override
  String get sendTextTitle => 'Send text';

  @override
  String get sendTextHint => 'Enter or paste text';

  @override
  String get sendLinkTitle => 'Send link';

  @override
  String get sendLinkHint => 'https://example.com';

  @override
  String get invalidLink => 'Enter a valid link';

  @override
  String get add => 'Add';

  @override
  String get sendNow => 'Send';

  @override
  String sendTo(String alias) {
    return 'Send to $alias';
  }

  @override
  String get incomingTransfer => 'Incoming';

  @override
  String get accept => 'Accept';

  @override
  String get decline => 'Decline';

  @override
  String get waitingApproval => 'Waiting for acceptance...';

  @override
  String get sending => 'Sending';

  @override
  String get receiving => 'Receiving';

  @override
  String get transferCompleted => 'Completed';

  @override
  String get transferDeclined => 'Declined';

  @override
  String get transferCancelled => 'Cancelled';

  @override
  String get transferFailed => 'Transfer failed';

  @override
  String get savedToDownloads => 'Saved to Download/YunConnect';

  @override
  String get done => 'Done';

  @override
  String get receivedText => 'Received text';

  @override
  String get folderEmpty => 'Folder is empty';

  @override
  String get historyEmpty => 'No transfers yet';

  @override
  String get filterAll => 'All';

  @override
  String get filterReceived => 'Received';

  @override
  String get filterSent => 'Sent';

  @override
  String get clearHistory => 'Clear history';

  @override
  String get clearHistoryConfirm => 'Delete all local transfer history?';

  @override
  String get delete => 'Delete';

  @override
  String get justNow => 'Just now';

  @override
  String minutesAgo(int count) {
    return '${count}m ago';
  }

  @override
  String hoursAgo(int count) {
    return '${count}h ago';
  }

  @override
  String get readyToReceive => 'Ready to receive';

  @override
  String get receiveAccept => 'Accept';

  @override
  String get saveFolder => 'Save folder';

  @override
  String get autoAccept => 'Auto accept';

  @override
  String get visibleOnNetwork => 'Visible on network';

  @override
  String get appearance => 'Appearance';

  @override
  String get themeAuto => 'Auto';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get sendingPanel => 'Sending';

  @override
  String get waitingStatus => 'Waiting';

  @override
  String get openFolder => 'Open folder';

  @override
  String get clipboardPickerTitle => 'Select from Clipboard';

  @override
  String get clipboardPasteHint =>
      'Tap here to paste from keyboard or system clipboard';

  @override
  String get clipboardCurrentTag => 'Current';

  @override
  String get clipboardSelectPrompt => 'Select one or more items below to send:';

  @override
  String get openWinClipboard => 'Open Clipboard (Win+V)';

  @override
  String get dropFilesHint => 'Drop file or multiple files here to send';

  @override
  String droppedAdded(int count) {
    return 'Added $count items — tap a device to send';
  }

  @override
  String get resetDefaultFolder => 'Default';

  @override
  String get pickCustomFolder => 'Choose folder';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get sandboxClipboardHint =>
      'File is outside macOS sandbox access — drag & drop it into the app or use Files';

  @override
  String get quickShareLabel => 'Android Quick Share';

  @override
  String get quickShareDesc => 'Receive directly from Android Quick Share';

  @override
  String get webDropLabel => 'Web Drop (QR)';

  @override
  String get webDropDesc =>
      'Receive from iPhone/Mac Safari without installing an app';

  @override
  String get webDropTitle => 'Web Drop · Scan QR';

  @override
  String get webDropSubtitle =>
      'Open on iPhone, Mac, or any browser on the same Wi-Fi to send files or text:';

  @override
  String get pinCodeLabel => 'PIN';

  @override
  String get shareAirDrop => 'AirDrop';

  @override
  String get rustEngineActive => 'Rust High-Speed Core';

  @override
  String get dartEngineActive => 'Standard Dart Core';
}
