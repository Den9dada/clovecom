// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'CloveCOM';

  @override
  String get navGroupCommunication => 'Communication';

  @override
  String get navGroupTools => 'Tools';

  @override
  String get navModuleCommunication => 'Interfaces';

  @override
  String get navModuleCh34x => 'CH34x Debug';

  @override
  String get navModuleToolbox => 'Toolbox';

  @override
  String get navModuleProtocolEditor => 'Protocol Editor';

  @override
  String get navModuleLua => 'Lua';

  @override
  String get commonOk => 'OK';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonClose => 'Close';

  @override
  String get commonSave => 'Save';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonClear => 'Clear';

  @override
  String get commonReset => 'Reset';

  @override
  String get commonImport => 'Import';

  @override
  String get commonExport => 'Export';

  @override
  String get commonRefresh => 'Refresh';

  @override
  String get commonCopy => 'Copy';

  @override
  String get commonCopied => 'Copied';

  @override
  String get commonSearch => 'Search';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonApply => 'Apply';

  @override
  String get commonCreate => 'New';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonBrowse => 'Browse';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsTooltip => 'Application settings';

  @override
  String get settingsUpdateAvailableSemantics => 'Update available';

  @override
  String get settingsSearchPlaceholder => 'Search settings';

  @override
  String get settingsSearchClearTooltip => 'Clear search';

  @override
  String get settingsSearchResultsTitle => 'Search Results';

  @override
  String get settingsNoMatch => 'No matching settings found';

  @override
  String get settingsWindowRestoreTooltip => 'Restore settings window';

  @override
  String get settingsWindowMaximizeTooltip => 'Maximize settings window';

  @override
  String get settingsCloseTooltip => 'Close settings';

  @override
  String get settingsNavGeneral => 'General';

  @override
  String get settingsNavGeneralKeywords =>
      'general language locale english chinese system 通用 语言 界面语言 中文 英文 跟随系统';

  @override
  String get settingsNavAppearance => 'Appearance';

  @override
  String get settingsNavAppearanceKeywords =>
      'theme appearance color light dark system custom import export json 外观 主题 配色 浅色 深色';

  @override
  String get settingsNavAbout => 'About';

  @override
  String get settingsNavAboutKeywords =>
      'clovecom version auto update check interval download install changelog github homepage 关于 版本 更新';

  @override
  String get settingsGeneralGroupLanguage => 'Language';

  @override
  String get settingsGeneralLanguageTitle => 'Display language';

  @override
  String get settingsGeneralLanguageDetail =>
      'Applies immediately. System uses Simplified Chinese on Chinese locales and falls back to English otherwise.';

  @override
  String get settingsLanguageSystem => 'System';

  @override
  String get settingsLanguageZh => '简体中文';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get rttBackendJlinkDll => 'J-Link DLL (Direct)';

  @override
  String get rttBackendProbeRs => 'probe-rs (Multi-probe)';

  @override
  String get rttBackendTcpServer => 'Local RTT Server (TCP)';

  @override
  String get rttControlBlockModeAuto => 'Auto Scan RAM';

  @override
  String get rttControlBlockModeRange => 'Scan Range';

  @override
  String get rttControlBlockModeExact => 'Fixed Address';

  @override
  String get rttControlBlockModeElf => 'Resolve from .elf Symbol';

  @override
  String get luaCategoryInteraction => 'Interactive Protocol';

  @override
  String get luaCategoryGeneral => 'General Script';

  @override
  String get interfaceKindSerial => 'Serial';

  @override
  String get interfaceKindNic => 'Network';

  @override
  String get interfaceKindRtt => 'RTT Debug';

  @override
  String get udpModeUnicast => 'Unicast';

  @override
  String get udpModeBroadcast => 'Broadcast';

  @override
  String get linkStateConnecting => 'Connecting';

  @override
  String get linkStateConnected => 'Connected';

  @override
  String get linkStateRetrying => 'Reconnecting';

  @override
  String get linkStateDisconnected => 'Disconnected';

  @override
  String get coreErrConnectionIdEmpty => 'Connection ID cannot be empty';

  @override
  String get coreErrConnectionNameEmpty => 'Connection name cannot be empty';

  @override
  String get coreErrFlowControlInvalid => 'Invalid flow control mode';

  @override
  String get coreErrUdpPeerInvalid =>
      'UDP fixed peer must specify a valid host and port';

  @override
  String get coreErrSerialConfigInvalid => 'Invalid serial configuration';

  @override
  String get coreErrNetworkConfigInvalid => 'Invalid network host or port';

  @override
  String get coreErrHexParseInvalid => 'Invalid HEX format';

  @override
  String get coreErrProtocolInUse =>
      'Protocol is currently in use by an active task and cannot be deleted';

  @override
  String get windowCollapseNav => 'Collapse navigation';

  @override
  String get windowExpandNav => 'Expand navigation';

  @override
  String get windowResizeNavSemantics =>
      'Resize sidebar width, double-click to reset';

  @override
  String get windowMinimize => 'Minimize';

  @override
  String get windowMaximize => 'Maximize';

  @override
  String get windowRestore => 'Restore';

  @override
  String get windowClose => 'Close';

  @override
  String get dialogBarrierClose => 'Close dialog';

  @override
  String get dialogNamePlaceholder => 'Enter name';

  @override
  String get themeModeSystem => 'System';

  @override
  String get themeModeLight => 'Light';

  @override
  String get themeModeDark => 'Dark';

  @override
  String get themeGroupTitle => 'Theme';

  @override
  String get themeModeTitle => 'Color mode';

  @override
  String get themeModeDetail =>
      'Automatically match the system appearance when set to System';

  @override
  String get themeSchemeTitle => 'Theme preset';

  @override
  String get themeSchemeDetail =>
      'Choose light/dark presets or manage custom themes';

  @override
  String get themeCustomTag => 'Custom';

  @override
  String get themeLightSection => 'Light themes';

  @override
  String get themeDarkSection => 'Dark themes';

  @override
  String get themeImportJson => 'Import theme JSON…';

  @override
  String get themeExportTemplate => 'Export current theme template…';

  @override
  String get themeOpenDir => 'Open themes folder';

  @override
  String get themeReloadCustom => 'Reload custom themes';

  @override
  String get themeFileGroupLabel => 'Winc Theme Config (JSON)';

  @override
  String themeImportedWithWarnings(String name, int count) {
    return 'Imported theme \"$name\" ($count field warnings)';
  }

  @override
  String themeImportedApplied(String name) {
    return 'Imported and applied theme \"$name\"';
  }

  @override
  String themeImportFailed(String error) {
    return 'Failed to import theme: $error';
  }

  @override
  String themeExportedTemplate(String name) {
    return 'Exported theme template \"$name\"';
  }

  @override
  String themeExportFailed(String error) {
    return 'Failed to export theme template: $error';
  }

  @override
  String themeOpenDirFailed(String error) {
    return 'Failed to open themes folder: $error';
  }

  @override
  String themeReloadedWithWarnings(int count, String first) {
    return 'Themes reloaded with $count warnings: $first';
  }

  @override
  String get themeReloadedSuccess => 'Custom themes reloaded';

  @override
  String themeTooltipSummary(String name, String mode) {
    return 'Appearance: $name ($mode)';
  }

  @override
  String aboutVersionLabel(String version) {
    return 'Version $version';
  }

  @override
  String get aboutGroupUpdates => 'Updates';

  @override
  String get aboutUpdatesUnsupported =>
      'In-app updates are not supported in this environment.';

  @override
  String get aboutGroupLinks => 'Links';

  @override
  String get aboutLinkChangelog => 'Changelog';

  @override
  String get aboutLinkView => 'View';

  @override
  String aboutOpenLinkFailed(String url) {
    return 'Unable to open link: $url';
  }

  @override
  String get updateAutoCheckTitle => 'Auto-check updates';

  @override
  String updateAutoCheckEnabledDetail(String interval) {
    return 'Checks on startup and every $interval, notifying in the status bar';
  }

  @override
  String get updateAutoCheckDisabledDetail =>
      'Automatic checks disabled; you can still check manually';

  @override
  String get updateSoftwareTitle => 'Software update';

  @override
  String get updateCheckButton => 'Check for updates';

  @override
  String get updateCheckingButton => 'Checking…';

  @override
  String get updateDownloadButton => 'Download update';

  @override
  String get updateRestartInstallButton => 'Restart to install';

  @override
  String updateStatusReady(String version) {
    return 'Version $version verified. Save your work and restart to install.';
  }

  @override
  String updateStatusRestarting(String version) {
    return 'Restarting to install version $version…';
  }

  @override
  String updateStatusAvailable(String version) {
    return 'New version $version available';
  }

  @override
  String updateStatusDownloading(String version) {
    return 'Downloading version $version';
  }

  @override
  String get updateStatusChecking => 'Checking for updates…';

  @override
  String get updateStatusManual => 'Manually check for CloveCOM updates';

  @override
  String get updateStatusNoRelease => 'No official release available yet.';

  @override
  String get updateStatusLatest => 'CloveCOM is up to date';

  @override
  String get updateIntervalDisabled => 'Off';

  @override
  String get updateIntervalFiveMinutes => '5 min';

  @override
  String get updateIntervalSixHours => '6 hours';

  @override
  String get updateIntervalDay => 'Daily';

  @override
  String get updateIntervalWeek => 'Weekly';

  @override
  String get updateErrNetwork =>
      'Cannot reach the update server. Check your network and try again.';

  @override
  String get updateErrFileSystem =>
      'Failed to save update package. Check disk space and permissions.';

  @override
  String get updateErrLauncher => 'Failed to launch the update installer.';

  @override
  String get updateErrUnsupported =>
      'In-app updates are not supported in this environment.';

  @override
  String get updateErrGeneric => 'Operation failed. Please try again later.';

  @override
  String get updateActionDownloading => 'Downloading…';

  @override
  String updateActionDownloadingPercent(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get updateActionRestart => 'Restart';

  @override
  String get updateActionRestarting => 'Restarting…';

  @override
  String get updateActionUpdate => 'Update';

  @override
  String get updateActionRetry => 'Retry update';

  @override
  String get updateReadyTooltip =>
      'Save your work and click to exit, install in the background, and relaunch.';

  @override
  String get updateDialogTitle => 'Check for Updates';

  @override
  String get updateDialogIntervalTooltip => 'Automatic update check interval';

  @override
  String updateDialogCurrentVersion(String version) {
    return 'Current version: $version';
  }

  @override
  String get updateDialogChecking => 'Checking for updates…';

  @override
  String get updateDialogNoRelease =>
      'No official release is currently available. Please try again later.';

  @override
  String get updateDialogLatest => 'You are on the latest version.';

  @override
  String updateDialogFoundVersion(String version) {
    return 'New version available: $version';
  }

  @override
  String get updateDialogDownloadHint =>
      'Restart to install after download completes. Please save your work first.';

  @override
  String get updateDialogReadyHint =>
      'Installer downloaded and verified. Ready to restart.';

  @override
  String get updateDialogRecheck => 'Check again';

  @override
  String get commonSelectAll => 'Select All';

  @override
  String get luaDocsTitle => 'Lua Docs';

  @override
  String get luaDocsTabApi => 'API Reference';

  @override
  String get luaDocsTabGuide => 'Script Guide';

  @override
  String get luaDocsTabPrompts => 'AI Prompts';

  @override
  String get luaDocsCloseTooltip => 'Close panel';

  @override
  String get luaDocsLoadFailed =>
      'Failed to load Lua documentation. Please reopen the panel.';

  @override
  String get luaDocsAllApi => 'All API Reference';

  @override
  String get luaDocsAllGuide => 'All Guide Sections';

  @override
  String get luaDocsAllPrompts => 'All Prompt Sections';

  @override
  String get luaDocsIntroApi => 'API Conventions';

  @override
  String get luaDocsIntroGuide => 'Overview';

  @override
  String get luaDocsIntroPrompts => 'Prompt Guide';

  @override
  String get luaDocsCopyInteractionPromptTooltip =>
      'Copy Interactive Protocol AI prompt';

  @override
  String get luaDocsCopyGeneralPromptTooltip => 'Copy General Script AI prompt';

  @override
  String luaDocsCopiedPrompt(String category) {
    return 'Copied $category AI prompt';
  }

  @override
  String get luaDocsTransparencyLabel => 'Opacity';

  @override
  String get luaDocsTransparencyTooltip =>
      'Drag or scroll to adjust panel transparency; click label to reset';

  @override
  String get editorCollapseReplace => 'Collapse replace';

  @override
  String get editorExpandReplace => 'Expand replace';

  @override
  String get editorFindPlaceholder => 'Find…';

  @override
  String get editorCaseSensitive => 'Match case';

  @override
  String get editorRegex => 'Regular expression';

  @override
  String get editorPrevMatch => 'Previous match';

  @override
  String get editorNextMatch => 'Next match';

  @override
  String get editorCloseFind => 'Close find (Esc)';

  @override
  String get editorReplacePlaceholder => 'Replace with…';

  @override
  String get editorReplace => 'Replace';

  @override
  String get editorReplaceAll => 'Replace All';

  @override
  String get luaTemplateGeneral => 'General Script';

  @override
  String get luaTemplateInteractionControl => 'Interactive Protocol · Control';

  @override
  String get luaTemplateInteractionFileSend =>
      'Interactive Protocol · File Send';

  @override
  String get luaTemplateInteractionFileReceive =>
      'Interactive Protocol · File Receive';

  @override
  String get luaFileFilterLabel => 'Lua Script';

  @override
  String luaStatusSummary(int interactions, int generals, String suffix) {
    return 'Lua Scripts: $interactions Interactive · $generals General$suffix';
  }

  @override
  String get luaToastInteractionSaved => 'Interactive protocol saved';

  @override
  String get luaToastGeneralSaved => 'General script saved';

  @override
  String get luaToastValidationStale =>
      'Validation result is outdated; please check the current script status';

  @override
  String get luaToastValidationPassed =>
      'Validation passed: Lua syntax and header config are valid';

  @override
  String luaToastValidationFailed(int count) {
    return 'Validation failed: $count issue(s) found, see Diagnostics below';
  }

  @override
  String luaToastValidationError(String error) {
    return 'Unable to validate script: $error';
  }

  @override
  String get luaToastImportedInteraction =>
      'Detected as Interactive Protocol and imported as draft';

  @override
  String get luaToastImportedGeneral => 'Imported as General Script draft';

  @override
  String get luaToastExported => 'Script exported';

  @override
  String get luaDefaultGeneralName => 'New General Script';

  @override
  String get luaDefaultControlName => 'New Control Protocol';

  @override
  String get luaDefaultFileSendName => 'New File Send Protocol';

  @override
  String get luaDefaultFileReceiveName => 'New File Receive Protocol';

  @override
  String get luaRenameInteractionTitle => 'Interactive Protocol Name';

  @override
  String get luaRenameGeneralTitle => 'General Script Name';

  @override
  String get luaDeleteInteractionTitle => 'Delete Interactive Protocol';

  @override
  String luaDeleteInteractionConfirm(String name) {
    return 'Interactive protocol \"$name\" is currently referenced. Deleting it will clear bindings on referencing sessions. Continue?';
  }

  @override
  String get luaDeleteConfirmButton => 'Delete';

  @override
  String get luaNewScript => 'New Script';

  @override
  String get luaImportScript => 'Import Script';

  @override
  String get luaImportScriptTooltip =>
      'Import .lua (auto-categorized by header)';

  @override
  String get luaExportScript => 'Export Script';

  @override
  String get luaExportScriptTooltip => 'Export current script';

  @override
  String get luaEmptyInteractions => 'No interactive protocols';

  @override
  String get luaEmptyGenerals => 'No general scripts';

  @override
  String get luaStateValidating => 'Validating';

  @override
  String get luaStateRunnable => 'Ready';

  @override
  String get luaStatePendingValidation => 'Unvalidated / Not Ready';

  @override
  String get luaStateReferencedSuffix => ' · In Use';

  @override
  String get luaStateRunning => 'Running';

  @override
  String luaStateSyntaxError(int count) {
    return 'Syntax Error ($count)';
  }

  @override
  String get luaRenameTooltip => 'Rename';

  @override
  String get luaEmptyWorkspaceTitle => 'Select or create a Lua script';

  @override
  String get luaEmptyWorkspaceDesc =>
      'Choose an Interactive Protocol or General Script from the left sidebar';

  @override
  String get luaRun => 'Run';

  @override
  String get luaStop => 'Stop';

  @override
  String get luaRunTooltip => 'Run current draft (F5)';

  @override
  String get luaStopTooltip => 'Stop execution';

  @override
  String get luaValidate => 'Validate';

  @override
  String get luaValidating => 'Validating…';

  @override
  String get luaUndoTooltip => 'Undo (Ctrl+Z)';

  @override
  String get luaRedoTooltip => 'Redo (Ctrl+Y)';

  @override
  String get luaFindReplaceTooltip => 'Find & Replace (Ctrl+F)';

  @override
  String luaTabOutput(int count) {
    return 'Output ($count)';
  }

  @override
  String luaTabDiagnostics(int count) {
    return 'Diagnostics ($count)';
  }

  @override
  String get luaCopyOutputTooltip => 'Copy output';

  @override
  String get luaCopiedOutputToast => 'Console output copied';

  @override
  String get luaClearOutputTooltip => 'Clear output';

  @override
  String get luaExpandPanelTooltip => 'Expand panel';

  @override
  String get luaCollapsePanelTooltip => 'Collapse panel';

  @override
  String get luaOutputEmptyHint =>
      'Click \"Run\" (F5) above to execute the current General Script; output will appear here';

  @override
  String get luaDiagnosticsEmptyHint =>
      'No syntax or configuration issues found';

  @override
  String protocolStatusSummary(int count) {
    return 'Protocol Library: $count Parser Protocol(s)';
  }

  @override
  String get protocolDeleteTitle => 'Delete Parser Protocol';

  @override
  String protocolDeleteReferencedConfirm(String name) {
    return 'Parser protocol \"$name\" is referenced by active sessions. Deleting it will revert those sessions to default display. Continue?';
  }

  @override
  String get protocolJsonFilter => 'Protocol JSON';

  @override
  String get protocolImportSuccess =>
      'Protocol imported as draft; save to apply';

  @override
  String protocolImportFailed(String error) {
    return 'Failed to import protocol: $error';
  }

  @override
  String get protocolExportSuccess => 'Protocol exported';

  @override
  String protocolExportFailed(String error) {
    return 'Failed to export protocol: $error';
  }

  @override
  String get protocolEmptyTitle => 'No protocols';

  @override
  String get protocolEmptyDesc =>
      'Create or import a Parser Protocol from the left sidebar';

  @override
  String get protocolListTitle => 'Protocols';

  @override
  String get protocolNewButton => 'New Protocol';

  @override
  String get protocolImportButton => 'Import';

  @override
  String get protocolExportButton => 'Export';

  @override
  String get protocolTreeEmptyDesc =>
      'Click \"New Protocol\" or \"Import\" above to get started';

  @override
  String get protocolNameRequired => 'Please enter a protocol name';

  @override
  String get protocolRenameTitle => 'Rename Protocol';

  @override
  String get protocolCollapseMessages => 'Collapse messages';

  @override
  String get protocolExpandMessages => 'Expand messages';

  @override
  String get protocolTagReferenced => 'In Use';

  @override
  String get protocolNoMessageTitle => 'No message types';

  @override
  String get protocolNoMessageDesc =>
      'Click \"Add Message\" above to edit frame fields';

  @override
  String get protocolTabFrameStructure => 'Frame Structure';

  @override
  String get protocolTabBinaryPreview => 'Binary Preview';

  @override
  String protocolMessageTypeLabel(String name) {
    return 'Message Type: $name';
  }

  @override
  String get protocolAddMessage => 'Add Message';

  @override
  String get protocolCopyMessage => 'Copy Message';

  @override
  String get protocolRenameMessageTitle => 'Rename Message Type';

  @override
  String get protocolMessageNameRequired => 'Please enter a message type name';

  @override
  String get protocolDeleteMessageTitle => 'Delete Message Type';

  @override
  String protocolDeleteMessageConfirm(String name) {
    return 'Delete \"$name\"? This change takes effect when you save the protocol.';
  }

  @override
  String get protocolStatusUnsaved => 'Unsaved';

  @override
  String get protocolStatusSaved => 'Saved';

  @override
  String get protocolDuplicateButton => 'Duplicate';

  @override
  String protocolDuplicateSuffix(String name) {
    return '$name Copy';
  }

  @override
  String get protocolDiscardChanges => 'Discard';

  @override
  String get protocolSaving => 'Saving…';

  @override
  String get protocolSaveButton => 'Save Protocol';

  @override
  String get protocolTestParse => 'Test Parse';

  @override
  String get protocolParseSucceeded => 'Parse OK';

  @override
  String get protocolParseFailed => 'Parse Failed';

  @override
  String get protocolTestAllMessages => 'Test All Message Types';

  @override
  String get protocolTestSelectedMessage => 'Test Selected Message Type';

  @override
  String get protocolHexTestTitle => 'HEX Test';

  @override
  String get protocolGenerateSample => 'Generate Sample';

  @override
  String get protocolSampleFrameLabel => 'Sample Frame:';

  @override
  String protocolParseResultSuccess(int count) {
    return 'Result: OK ($count frame(s))';
  }

  @override
  String protocolParseResultFailed(int count) {
    return 'Result: Failed ($count error(s))';
  }

  @override
  String protocolFrameSummary(int index, String type, int bytes) {
    return 'Frame #$index · $type · $bytes B';
  }

  @override
  String get protocolAllFixedLength => 'All fixed';

  @override
  String protocolFieldOffsetDetail(
    String name,
    int offset,
    int size,
    String value,
  ) {
    return '$name: offset $offset, size $size B, value $value';
  }

  @override
  String get protocolFieldLibraryTitle => 'Field Library';

  @override
  String get protocolFieldLibraryHint =>
      'Click a field to append to the current message';

  @override
  String get protocolFieldLibraryExpand => 'Expand field library';

  @override
  String get protocolFieldLibraryCollapse => 'Collapse field library';

  @override
  String get protocolFieldGroupBasic => 'Primitive Types';

  @override
  String get protocolFieldGroupProtocol => 'Protocol Fields';

  @override
  String protocolFieldAddFailed(String error) {
    return 'Failed to add field: $error';
  }

  @override
  String get protocolRoleHeader => 'Header';

  @override
  String get protocolRoleFrameId => 'Frame ID';

  @override
  String get protocolRoleLength => 'Length';

  @override
  String get protocolRoleData => 'Data';

  @override
  String get protocolRoleChecksum => 'Checksum';

  @override
  String get protocolRoleTail => 'Tail';

  @override
  String get protocolRoleSkip => 'Skip';

  @override
  String get protocolTypeUint => 'Unsigned Int';

  @override
  String get protocolTypeSint => 'Signed Int';

  @override
  String get protocolTypeFloat => 'Float';

  @override
  String get protocolTypeBytes => 'Bytes';

  @override
  String protocolFieldAttrHeader(String label) {
    return '$label Properties';
  }

  @override
  String protocolFieldDefaultName(String name) {
    return 'Default Name: $name';
  }

  @override
  String protocolFieldRoleValue(String role) {
    return 'Role: $role';
  }

  @override
  String protocolFieldDataTypeValue(String type) {
    return 'Data Type: $type';
  }

  @override
  String protocolFieldSizeValue(int size) {
    return 'Size: $size B';
  }

  @override
  String protocolFieldEndianValue(String endian) {
    return 'Byte Order: $endian';
  }

  @override
  String get protocolEndianLittle => 'Little-Endian';

  @override
  String get protocolEndianBig => 'Big-Endian';

  @override
  String protocolFieldScaleBiasValue(String scale, String bias) {
    return 'Scale: $scale, Bias: $bias';
  }

  @override
  String protocolFieldFixedBytesValue(String hex) {
    return 'Fixed Bytes: $hex';
  }

  @override
  String protocolFieldPositionValue(String mode) {
    return 'Positioning: $mode';
  }

  @override
  String get protocolPositionFromEnd => 'Offset from frame end';

  @override
  String get protocolPositionSequential => 'Sequential order';

  @override
  String protocolFieldSemanticValue(String semantic) {
    return 'Semantic Mapping: $semantic';
  }

  @override
  String get protocolSelectFieldHint => 'Select a field to inspect properties';

  @override
  String get protocolFieldPropertiesTitle => 'Field Properties';

  @override
  String get protocolByteOffsetPending => 'Pending';

  @override
  String protocolByteOffsetValue(String offset) {
    return 'Byte Offset: $offset';
  }

  @override
  String get protocolFieldNameLabel => 'Field Name';

  @override
  String get protocolDataTypeLabel => 'Data Type';

  @override
  String get protocolFieldRoleLabel => 'Field Role';

  @override
  String get protocolLengthBytesLabel => 'Length (bytes)';

  @override
  String protocolAutoLengthValue(String formula) {
    return 'Auto Length: $formula';
  }

  @override
  String get protocolSampleValueLabel => 'Sample Value';

  @override
  String get protocolFixedBytesHexLabel => 'Fixed Bytes (HEX)';

  @override
  String get protocolEndianLabel => 'Byte Order';

  @override
  String get protocolScaleLabel => 'Scale';

  @override
  String get protocolBiasLabel => 'Bias';

  @override
  String get protocolDescriptionLabel => 'Description';

  @override
  String get protocolCoverageNoAuto => 'No auto-calculation (all fixed)';

  @override
  String get protocolCoverageTitle => 'Length Coverage';

  @override
  String get protocolCoverageStart => 'Start Field';

  @override
  String get protocolCoverageEnd => 'End Field';

  @override
  String get protocolCoverageAutoField => 'Auto-Length Field (bytes, optional)';

  @override
  String get protocolCoverageHint =>
      'Leave unset when all fields are fixed. When a variable-length payload is selected, its type is set to bytes and its size equals Length minus all other covered fields. Enter HEX bytes for sample value.';

  @override
  String get protocolCoverageRemove => 'Remove Coverage';

  @override
  String get protocolSettingsTitle => 'Protocol Settings';

  @override
  String get protocolFrameTypeLabel => 'Frame Mode';

  @override
  String get protocolFrameTypeFixed => 'Fixed Length';

  @override
  String get protocolFrameTypeLength => 'Length Field';

  @override
  String get protocolFrameTypeTail => 'Tail Delimited';

  @override
  String get protocolFrameTypeCoverage => 'Length Coverage';

  @override
  String get protocolLengthFieldLabel => 'Length Field';

  @override
  String get protocolLengthMultiplierLabel => 'Length Multiplier';

  @override
  String get protocolLengthAdjustmentLabel => 'Length Adjustment';

  @override
  String get protocolCoverageConfigHint =>
      'Select each length field to configure its coverage range; other fields remain fixed.';

  @override
  String protocolRemoveCoverageTooltip(String field) {
    return 'Remove coverage rule for $field';
  }

  @override
  String get protocolMaxFrameLengthLabel => 'Max Frame Length (bytes)';

  @override
  String get protocolChecksumRuleLabel => 'Checksum';

  @override
  String get protocolChecksumNone => 'None';

  @override
  String get protocolStructureEmptyTitle =>
      'Click a field from the Field Library to add';

  @override
  String protocolStructureHeader(int count) {
    return 'Frame Fields ($count)';
  }

  @override
  String get protocolAddFieldButton => 'Add Field';

  @override
  String get protocolDragReorderTooltip => 'Drag to reorder fields';

  @override
  String get protocolMoveUpTooltip => 'Move Up';

  @override
  String get protocolMoveDownTooltip => 'Move Down';

  @override
  String get toolboxToolBinLink => 'BIN Merge';

  @override
  String get toolboxToolCrc => 'CRC Calculator';

  @override
  String get toolboxFilePoolTitle => 'Files';

  @override
  String toolboxFilePoolCount(int count) {
    return 'Files ($count)';
  }

  @override
  String get toolboxFilePoolOpenTooltip => 'Open floating file list';

  @override
  String get toolboxFilePoolCloseTooltip => 'Close floating file list';

  @override
  String get toolboxFilePoolCollapseTooltip => 'Collapse file list';

  @override
  String get toolboxFilePoolAddTooltip => 'Add files to list';

  @override
  String get toolboxFilePoolClearTooltip => 'Clear file list';

  @override
  String toolboxFilePoolHint(String tool) {
    return 'Double-click to load into $tool';
  }

  @override
  String get toolboxFilePoolFilterPlaceholder => 'Filter by file name or path…';

  @override
  String get toolboxFilePoolEmpty =>
      'Drop files anywhere here, or click + above to add';

  @override
  String get toolboxFilePoolNoMatch => 'No matching files';

  @override
  String toolboxFilePoolDropBanner(String tool) {
    return 'Release to add to file list and load into \"$tool\"';
  }

  @override
  String get toolboxFilePoolIsolationHint =>
      'Tool workspaces are isolated; double-click items in the right file list to reuse';

  @override
  String toolboxFilePoolPartialUnsupported(int count, String tool) {
    return 'Added to file list; $count file(s) are not supported by \"$tool\"';
  }

  @override
  String toolboxFilePoolAllUnsupported(String tool) {
    return 'Added to file list; \"$tool\" does not support the dropped file format';
  }

  @override
  String toolboxFileEntryUnsupported(String name, String tool) {
    return '\"$name\" is not supported by \"$tool\"';
  }

  @override
  String toolboxFileEntryLoadTooltip(String path, String tool) {
    return '$path\nDouble-click to load into \"$tool\"';
  }

  @override
  String toolboxFileEntryUnsupportedTooltip(String path, String tool) {
    return '$path\nExtension not supported by \"$tool\"';
  }

  @override
  String toolboxFileEntryNotApplicable(String size) {
    return '$size · N/A';
  }

  @override
  String toolboxFileEntryLoadAction(String tool) {
    return 'Load into \"$tool\"';
  }

  @override
  String get toolboxFileEntryRemoveTooltip => 'Remove from list';

  @override
  String get toolboxTabCloseTooltip => 'Close tab';

  @override
  String get toolboxErrorCloseTooltip => 'Dismiss error';

  @override
  String get toolboxDropChooseFile => 'Choose File';

  @override
  String get toolboxDropSupportedFiles => 'Supported Files';

  @override
  String get toolboxDropIgnoredUnsupported =>
      'Unsupported file types were ignored';

  @override
  String get toolboxHexViewerEmpty =>
      'Drop or import a file to inspect HEX/ASCII data';

  @override
  String binLinkStatusOverlap(int count, String used) {
    return '$count segment(s) | $used | Overlap detected';
  }

  @override
  String binLinkStatusNormal(int count, String used) {
    return '$count segment(s) | $used';
  }

  @override
  String binLinkStatusPaddingSuffix(String padding) {
    return ' | Padding $padding';
  }

  @override
  String get binLinkStatusReady => 'Ready — drop or open a BIN file';

  @override
  String get binLinkCustomFillTitle => 'Custom Fill Byte';

  @override
  String get binLinkCustomFillPlaceholder => 'Enter single HEX byte, e.g. FF';

  @override
  String get binLinkFileFilter => 'BIN File';

  @override
  String binLinkOverwriteTag(String name) {
    return '$name [Overwrite]';
  }

  @override
  String binLinkPaddingLabel(String amount) {
    return 'Padding $amount';
  }

  @override
  String binLinkPaddingHexLabel(int count, String hex) {
    return 'Padding $count B ($hex)';
  }

  @override
  String binLinkMinimapJump(String label) {
    return 'Jump to $label';
  }

  @override
  String get binLinkDropHint => 'Drop BIN files here to import';

  @override
  String get binLinkImportBin => 'Import BIN';

  @override
  String get binLinkAddSegment => 'Add Segment';

  @override
  String get binLinkAutoArrange => 'Auto Arrange';

  @override
  String get binLinkCheckConflict => 'Check Overlaps';

  @override
  String get binLinkExportBin => 'Export BIN';

  @override
  String get binLinkFillPrefix => 'Fill:';

  @override
  String get binLinkActionsTooltip => 'Actions';

  @override
  String get binLinkCustomFillOption => 'Custom…';

  @override
  String get binLinkStateError => 'Error';

  @override
  String get binLinkStateReady => 'Ready';

  @override
  String binLinkStatusSegments(int enabled, int total) {
    return 'Segments: $enabled/$total';
  }

  @override
  String binLinkStatusUsed(String used) {
    return 'Used: $used';
  }

  @override
  String binLinkStatusPadding(String padding) {
    return 'Padding: $padding';
  }

  @override
  String get binLinkConflictDetected => 'Overlap Detected';

  @override
  String get binLinkNoConflict => 'No Conflicts';

  @override
  String get binLinkNoEnabledSegments => 'No enabled segments';

  @override
  String get binLinkEmptyListTitle => 'No segments added';

  @override
  String get binLinkEmptyListDesc =>
      'Click \"Import BIN\" above or drop files here';

  @override
  String get binLinkAlignNone => 'None';

  @override
  String get binLinkTagSize => 'Size';

  @override
  String get binLinkTagFill => 'Padding';

  @override
  String binLinkOverlapWith(String name) {
    return 'Overlaps with $name';
  }

  @override
  String get binLinkHexInputPlaceholder =>
      'Enter HEX bytes, e.g. 48 65 6C 6C 6F';

  @override
  String get binLinkToggleDisable => 'Click to disable';

  @override
  String get binLinkToggleEnable => 'Click to enable';

  @override
  String get binLinkAddressLabel => 'Address';

  @override
  String get binLinkAddressLockedTooltip => 'Address locked (click to unlock)';

  @override
  String get binLinkAddressUnlockTooltip =>
      'Lock address (preserved on auto-arrange and drag)';

  @override
  String get binLinkAlignLabel => 'Align';

  @override
  String get binLinkAlignDisabledPlaceholder => 'No align';

  @override
  String get binLinkAlignPlaceholder => 'None / 4K';

  @override
  String get binLinkAlignOverwriteTooltip =>
      'Overwrite segments do not apply alignment padding';

  @override
  String get binLinkAlignSelectTooltip =>
      'Select alignment or type custom value (e.g. 4K / 0x1000)';

  @override
  String get binLinkDeleteSegmentTooltip => 'Delete segment';

  @override
  String get binLinkModeOverwriteTooltip =>
      'Overwrite mode (may overlap existing segments; click to switch to Insert)';

  @override
  String get binLinkModeInsertTooltip =>
      'Insert mode (occupies exclusive address range; click to switch to Overwrite)';

  @override
  String get binLinkModeOverwrite => 'Overwrite';

  @override
  String get binLinkModeInsert => 'Insert';

  @override
  String get crcStatusReady => 'Ready — drop or open files';

  @override
  String get crcStatusNoSelection => 'No file selected';

  @override
  String crcFilePreview(int selected, int total, String size) {
    return 'Files: $selected / $total selected · $size';
  }

  @override
  String get crcDataInputTitle => 'Data Input';

  @override
  String get crcInputModeFile => 'File';

  @override
  String get crcHexPlaceholder => 'e.g. 31 32 33 34';

  @override
  String get crcAsciiPlaceholder => 'e.g. hello world';

  @override
  String get crcImportFilesTitle => 'Import Files';

  @override
  String get crcImportFilesSubtitle =>
      'Drop or click to select files for CRC calculation (multi-select supported)';

  @override
  String get crcParamsTitle => 'CRC Parameters';

  @override
  String get crcPresetModel => 'Preset Model';

  @override
  String get crcCustomModel => 'Custom';

  @override
  String get crcParamWidth => 'Width (WIDTH)';

  @override
  String get crcParamPoly => 'Polynomial (POLY, HEX)';

  @override
  String get crcParamInit => 'Initial Value (INIT, HEX)';

  @override
  String get crcParamXorOut => 'Final XOR (XOROUT, HEX)';

  @override
  String get crcParamRefIn => 'Reflect Input (REFIN)';

  @override
  String get crcParamRefOut => 'Reflect Output (REFOUT)';

  @override
  String get crcPresetListTooltip => 'View CRC parameter presets';

  @override
  String get crcPresetListTitle => 'CRC Parameter Models';

  @override
  String get crcDocTitle => 'CRC Reference';

  @override
  String get crcDocIntro =>
      'CRC (Cyclic Redundancy Check) is a widely used error-detecting code in data communications. The sender computes a polynomial remainder over the payload and appends it to the frame; the receiver recomputes it with matching parameters to verify integrity.';

  @override
  String get crcDocModelHeading => 'Parameter Definitions:';

  @override
  String get crcDocName => 'NAME: Parameter model name.';

  @override
  String get crcDocWidth => 'WIDTH: Checksum bit width.';

  @override
  String get crcDocPoly =>
      'POLY: Generator polynomial in HEX (implicit leading 1 omitted; e.g., CRC-32 uses 0x04C11DB7 for 0x104C11DB7).';

  @override
  String get crcDocInit => 'INIT: Initial register value in HEX.';

  @override
  String get crcDocRefIn =>
      'REFIN: Whether each input byte is bit-reflected (True / False).';

  @override
  String get crcDocRefOut =>
      'REFOUT: Whether the computed register is bit-reflected before XOROUT (True / False).';

  @override
  String get crcDocXorOut =>
      'XOROUT: Final XOR mask applied to produce the CRC output.';

  @override
  String get crcTableColName => 'Name';

  @override
  String get crcTableColWidth => 'Width';

  @override
  String get crcTableColPoly => 'Poly';

  @override
  String get crcTableColInit => 'Init';

  @override
  String get crcTableColXorOut => 'XorOut';

  @override
  String get crcTableColRefIn => 'RefIn';

  @override
  String get crcTableColRefOut => 'RefOut';

  @override
  String get crcPolyPlaceholder => 'e.g. 8005';

  @override
  String get crcInitPlaceholder => 'e.g. FFFF';

  @override
  String get crcXorOutPlaceholder => 'e.g. 0000';

  @override
  String get crcResultTitle => 'Result';

  @override
  String get crcCalculating => 'Calculating CRC…';

  @override
  String get crcInputPrompt => 'Enter data';

  @override
  String get crcCannotCalculate => 'Unable to calculate (check input)';

  @override
  String crcByteLength(int count) {
    return 'Length: $count bytes';
  }

  @override
  String get crcRemoveFileTooltip => 'Remove';

  @override
  String hxeStatusFiles(int count, String name, String size, String unsaved) {
    return '$count file(s) · $name · $size$unsaved';
  }

  @override
  String get hxeStatusUnsavedSuffix => ' · Unsaved';

  @override
  String get hxeStatusReady =>
      'Ready — drop HEX/BIN files or double-click from the right file list';

  @override
  String hxeCopiedOffset(String offset) {
    return 'Copied offset: 0x$offset';
  }

  @override
  String get hxeClipboardEmpty => 'Clipboard is empty';

  @override
  String get hxeNoFiles => 'Import a HEX or BIN file first';

  @override
  String get hxeExportBusy => 'An export is already in progress';

  @override
  String get hxeChooseFolder => 'Select batch export folder';

  @override
  String get hxeExistingFiles => 'The following files already exist';

  @override
  String get hxeOverwriteAll => 'Overwrite all';

  @override
  String get hxeSkipExisting => 'Skip existing files';

  @override
  String get hxeExportReport => 'Export results';

  @override
  String hxeExportCounts(int saved, int failed, int skipped) {
    return 'Saved $saved, failed $failed, skipped $skipped';
  }

  @override
  String get hxePreflightFailed => 'Preflight failed. No files were written.';

  @override
  String get hxeTargetCollision =>
      'Multiple documents have the same destination';

  @override
  String get hxeDestinationChanged =>
      'The destination changed after confirmation and was left untouched';

  @override
  String get hxeUnifiedAddress => 'Use one start address for all files';

  @override
  String get hxeOriginalBases =>
      'Each file keeps its original base address by default. BIN files start at 0.';

  @override
  String get hxeInvalidAddress =>
      'Enter a valid start address. The output range must not exceed 0xFFFFFFFF.';

  @override
  String get hxeExportHexTitle => 'Export HEX - Start Address';

  @override
  String get hxeBatchExportHexTitle => 'Batch Export HEX - Start Address';

  @override
  String get hxeExportHexDesc =>
      'Set the start address (offset) for the HEX output';

  @override
  String get hxeSkipAddressHoles => 'Skip address gaps';

  @override
  String get hxeAddressHoleLegend => 'Address gap';

  @override
  String get hxeAddressHoleTooltip =>
      'FF is a placeholder in address gaps. FF bytes in the file are valid data and look like all other bytes.';

  @override
  String get hxeSkipAddressHolesHint =>
      'Gaps are filled with FF by default. Select this to skip all gaps, including leading and trailing gaps, and keep all data, including original FF bytes.';

  @override
  String get hxeNoAddressHolesHint =>
      'This file has no address gaps. All bytes, including FF, are valid data and will be kept.';

  @override
  String get hxeBinNoAddressHolesHint =>
      'BIN files use consecutive addresses, so there are no gaps to skip. All bytes, including FF, will be kept.';

  @override
  String get hxeBatchNoAddressHolesHint =>
      'None of the files in this batch have address gaps. All bytes, including FF, will be kept.';

  @override
  String get hxeStartAddressLabel => 'Start Address';

  @override
  String get hxeStartAddressPlaceholder => 'HEX (0x…) or decimal';

  @override
  String hxeTabTooltip(String path, String size, String unsaved) {
    return '$path\n$size$unsaved';
  }

  @override
  String get hxeUnsavedChangesSuffix => ' · Unsaved changes';

  @override
  String get binMenuUndo => 'Undo';

  @override
  String get binMenuCut => 'Cut';

  @override
  String get binMenuCopy => 'Copy';

  @override
  String get binMenuPasteInsert => 'Paste (Insert)';

  @override
  String get binMenuPasteOverwrite => 'Paste (Overwrite)';

  @override
  String get binMenuDelete => 'Delete';

  @override
  String get binMenuFillSelection => 'Fill Selection…';

  @override
  String get binMenuSelectRange => 'Select Range…';

  @override
  String get binMenuSelectAll => 'Select All';

  @override
  String get binMenuCopyOffset => 'Copy Current Offset';

  @override
  String get binMenuExportBin => 'Export BIN';

  @override
  String get binMenuExportHex => 'Export HEX…';

  @override
  String get binMenuBatchExportBin => 'Batch Export BIN';

  @override
  String get binMenuBatchExportHex => 'Batch Export HEX…';

  @override
  String binFillErrRandomRange(int pass) {
    return 'Pass #$pass random byte bounds must be integers (0–255)';
  }

  @override
  String binFillDialogTitle(int bytes) {
    return 'Fill Selection ($bytes B)';
  }

  @override
  String get binFillPassesTitle => 'Passes';

  @override
  String binFillPassLabel(int index) {
    return 'Pass #$index';
  }

  @override
  String get binFillAdd => 'Add';

  @override
  String get binFillOverwriteContent => 'Fill Pattern';

  @override
  String get binFillHexLabel => 'HEX Value:';

  @override
  String get binFillHexPlaceholder => 'e.g. 00 or DE AD';

  @override
  String get binFillRandomLabel => 'Random Bytes:';

  @override
  String get binFillRangeDecimal => 'Range (Decimal):';

  @override
  String get binFillPresetsTitle => 'Presets';

  @override
  String get binFillPresetZero => 'Zero Fill';

  @override
  String get binFillPresetDod => 'DoD 5220.22-M';

  @override
  String get binRangeErrEmpty => 'Buffer is empty; cannot select range';

  @override
  String get binRangeErrStartInvalid => 'Invalid start offset';

  @override
  String get binRangeErrEndBeforeStart => 'End offset must be ≥ start offset';

  @override
  String get binRangeErrLengthPositive => 'Length must be greater than 0';

  @override
  String binRangeErrOutOfBounds(String maxOffset) {
    return 'Range out of bounds (valid offset 0 – $maxOffset)';
  }

  @override
  String get binRangeDialogTitle => 'Select Range';

  @override
  String get binRangeStartLabel => 'Start Offset:';

  @override
  String get binRangeEndLabel => 'End Offset:';

  @override
  String get binRangeLengthLabel => 'Length:';

  @override
  String get binRangeRadixHex => 'HEX';

  @override
  String get binRangeRadixDec => 'DEC';

  @override
  String get binRangeRadixOct => 'OCT';

  @override
  String get ch34xDropHint => 'Release to load register map';

  @override
  String get ch34xDropFormatHint => 'Supports .xlsx format';

  @override
  String get ch34xDriverNotLoaded => 'CH341 driver not loaded';

  @override
  String ch34xConnectedDevice(String device) {
    return 'Connected to $device';
  }

  @override
  String ch34xReadyWithDevices(int count) {
    return 'Ready — $count device(s) available';
  }

  @override
  String get ch34xReadyNoDevice => 'Ready — No device detected';

  @override
  String get ch34xTabRegister => 'Registers';

  @override
  String get ch34xTabNewRegister => 'New Register';

  @override
  String get ch34xTabTransform => 'Bus Transfer';

  @override
  String get ch34xInfoInterface => 'Interface';

  @override
  String get ch34xInfoDeviceAddr => 'Device Addr';

  @override
  String get ch34xInfoSpeed => 'Speed';

  @override
  String get ch34xInfoBaseAddr => 'Base Addr';

  @override
  String get ch34xInfoByteOrder => 'Byte Order';

  @override
  String get ch34xInfoRegCount => 'Registers';

  @override
  String ch34xRegCountValue(int count) {
    return '$count';
  }

  @override
  String get ch34xNoDeviceDetected => 'No CH341 device detected';

  @override
  String get ch34xRefreshDevicesTooltip => 'Refresh device list';

  @override
  String get ch34xI2cSpeedPlaceholder => 'I2C Speed';

  @override
  String get ch34xDisconnect => 'Disconnect';

  @override
  String get ch34xConnecting => 'Connecting…';

  @override
  String get ch34xConnect => 'Connect';

  @override
  String get ch34xOpLogTitle => 'Operation Log';

  @override
  String get ch34xClearLogTooltip => 'Clear log';

  @override
  String get ch34xOpLogEmptyTitle => 'No operation logs';

  @override
  String get ch34xOpLogEmptyDesc =>
      'Register read and write operations will appear here';

  @override
  String get ch34xExcelFilter => 'Excel Workbook';

  @override
  String get ch34xNoRegSelectedTitle => 'No register selected';

  @override
  String get ch34xNoRegSelectedDesc =>
      'Select or create a register from the list to edit bit fields';

  @override
  String get ch34xChipConfigTitle => 'Chip Configuration';

  @override
  String get ch34xExportExcel => 'Export Excel';

  @override
  String get ch34xFieldModuleName => 'Module Name';

  @override
  String get ch34xFieldVersion => 'Version';

  @override
  String get ch34xFieldInterfaceType => 'Interface';

  @override
  String get ch34xFieldSpeedKhz => 'Speed (kHz)';

  @override
  String get ch34xDeselectAll => 'Deselect All';

  @override
  String get ch34xAddRegister => 'Add Register';

  @override
  String ch34xDeleteCount(int count) {
    return 'Delete ($count)';
  }

  @override
  String get ch34xBitWidthLabel => 'Width';

  @override
  String get ch34xRegEditTitle => 'Register Editor';

  @override
  String get ch34xDeleteRegisterTooltip => 'Delete register';

  @override
  String get ch34xFieldRegName => 'Register Name';

  @override
  String get ch34xFieldOffsetHex => 'Offset (HEX)';

  @override
  String get ch34xBitFieldSectionTitle => 'Bit Fields';

  @override
  String get ch34xAddBitField => '+ Add Field';

  @override
  String get ch34xBitFieldFull => 'Bits Full';

  @override
  String get ch34xNoBitFieldHint => 'No bit fields yet; click to add';

  @override
  String get ch34xFieldName => 'Name';

  @override
  String get ch34xFieldHighBit => 'MSB';

  @override
  String get ch34xFieldLowBit => 'LSB';

  @override
  String get ch34xFieldDescription => 'Description';

  @override
  String get ch34xRemoveBitFieldTooltip => 'Remove bit field';

  @override
  String get ch34xReadAll => 'Read All';

  @override
  String get ch34xWriteAll => 'Write All';

  @override
  String get ch34xRegModifiedUnsaved => 'Modified (not written)';

  @override
  String get ch34xDefaultValue => 'Default';

  @override
  String get ch34xRead => 'Read';

  @override
  String get ch34xWrite => 'Write';

  @override
  String get ch34xLoadRegMapTitle => 'Load Chip Register Map';

  @override
  String get ch34xLoadRegMapDesc => 'Drop an .xlsx file or click below to load';

  @override
  String get ch34xLoadExcel => 'Load Excel';

  @override
  String get ch34xLoadExcelTable => 'Load Excel Config';

  @override
  String get ch34xSelectRegDetailHint => 'Select a register to inspect details';

  @override
  String get ch34xI2cConfigTitle => 'I2C Transfer Settings';

  @override
  String get ch34xFieldRegAddr => 'Register Addr';

  @override
  String get ch34xFieldReadLength => 'Read Length';

  @override
  String get ch34xWriteDataHexLabel => 'Write Data (HEX)';

  @override
  String get ch34xWriteDataHexPlaceholder => 'e.g. 1A FF 00';

  @override
  String get ch34xBusScanTitle => 'I2C Bus Scan';

  @override
  String get ch34xStartScan => 'Start Scan';

  @override
  String ch34xScanningProgress(int progress) {
    return 'Scanning… $progress/128';
  }

  @override
  String ch34xFoundDevices(int count) {
    return 'Found $count device(s)';
  }

  @override
  String get ch34xCommLogTitle => 'Transfer Log';

  @override
  String get ch34xWaitingOp => 'Waiting for operation…';

  @override
  String commStatusSummary(int open, int connected) {
    return 'Interfaces · $open session(s) · $connected connected';
  }

  @override
  String get commNoRecordsToLocate =>
      'No data records available to locate in this session';

  @override
  String get commResizeSendBarSemantics =>
      'Resize send panel height, double-click to reset';

  @override
  String get commResizeSidebarSemantics =>
      'Resize sessions sidebar width, double-click to reset';

  @override
  String get commExpandSessionListTooltip => 'Expand sessions list';

  @override
  String get commExitFocusTooltip => 'Exit focus mode (F11)';

  @override
  String get commResizeGroupSemantics =>
      'Resize session group ratio, double-click to reset';

  @override
  String get commNewSessionTooltip => 'New Session';

  @override
  String get commNoOpenSessionTitle => 'No open session';

  @override
  String get commNoOpenSessionDesc =>
      'Double-click a session in the right sidebar to open';

  @override
  String get commPhaseOpen => 'Connected';

  @override
  String get commPhaseOpening => 'Connecting';

  @override
  String get commPhaseReconnecting => 'Reconnecting';

  @override
  String get commPhaseListening => 'Waiting for TCP client';

  @override
  String get commPhaseDisconnecting => 'Disconnecting';

  @override
  String get commPhaseDisconnectFailed => 'Disconnect failed';

  @override
  String get commPhaseFailed => 'Connection failed';

  @override
  String get commPhaseReleasing => 'Releasing resources';

  @override
  String get commPhaseClosed => 'Disconnected';

  @override
  String commCloseTabTooltip(String title) {
    return 'Close $title';
  }

  @override
  String get commSidebarTabSessions => 'Sessions';

  @override
  String get commSidebarTabQuickCommands => 'Quick Commands';

  @override
  String get commSidebarPanelOptionsTooltip => 'Panel options';

  @override
  String get commSidebarSplit => 'Split';

  @override
  String get commSidebarUnsplit => 'Unsplit';

  @override
  String get commSidebarClosePane => 'Close pane';

  @override
  String get commCollapseSessionListTooltip => 'Collapse sessions list';

  @override
  String get commResizeToolHeightSemantics =>
      'Resize tool section height, double-click to reset';

  @override
  String get commDropSplitLeft => 'Split Left';

  @override
  String get commDropSplitRight => 'Split Right';

  @override
  String get commDropSplitTop => 'Split Up';

  @override
  String get commDropSplitBottom => 'Split Down';

  @override
  String get commDropMergeTabs => 'Merge into Tabs';

  @override
  String get commActionNewSession => 'New Session';

  @override
  String get commActionOpenSession => 'Open Session';

  @override
  String get commActionDuplicateSession => 'Duplicate Session';

  @override
  String get commActionDeleteSession => 'Delete Session';

  @override
  String get commActionSessionConfig => 'Session Settings';

  @override
  String commDuplicateNameSuffix(String name) {
    return '$name (Copy)';
  }

  @override
  String get commErrColorFormat => 'Enter a 6-digit hex color, e.g. #3A78D4';

  @override
  String get commErrSessionDeleted => 'Session has been deleted';

  @override
  String get commErrSessionChanged =>
      'Session configuration changed; please reopen';

  @override
  String get commEditDisconnectHint =>
      'Disconnect the session before editing settings.';

  @override
  String get commFilterPlaceholder => 'Filter';

  @override
  String get commClearFilterSemantics => 'Clear filter';

  @override
  String get commToolbarConnectedTooltip => 'Connected · Click to disconnect';

  @override
  String commToolbarReconnectingTooltip(String detail) {
    return 'Disconnected ($detail) · Click to stop';
  }

  @override
  String get commToolbarConnectingTooltip => 'Connecting · Click to cancel';

  @override
  String get commToolbarListeningTooltip => 'Listening · Click to stop';

  @override
  String get commToolbarDisconnectedTooltip =>
      'Disconnected · Click to connect';

  @override
  String commToolbarTrafficTooltip(
    int rxBytes,
    int rxPackets,
    int txBytes,
    int txPackets,
    String chartHint,
  ) {
    return 'RX $rxBytes B ($rxPackets pkt) · TX $txBytes B ($txPackets pkt)$chartHint';
  }

  @override
  String get commToolbarTrafficCloseHint => ' · Click to close traffic chart';

  @override
  String get commToolbarTrafficOpenHint => ' · Click to view traffic chart';

  @override
  String get commToolbarCloseChartSemantics => 'Close traffic chart';

  @override
  String get commToolbarOpenChartSemantics => 'View traffic chart';

  @override
  String get commModeDebug => 'Debug';

  @override
  String get commModeTerminal => 'Terminal';

  @override
  String get commSearchCloseTooltip => 'Close find';

  @override
  String commHistoryWriteErrorToast(String error) {
    return '$error. Check disk space and permissions, then right-click and choose \"Recover History\".';
  }

  @override
  String commHistoryGapMissedToast(int missed) {
    return 'History gap · $missed received record(s) overwritten';
  }

  @override
  String commHistoryGapOverrunToast(int overruns) {
    return 'History gap · $overruns serial RX buffer overrun(s)';
  }

  @override
  String get commSerialPortEmpty =>
      'No serial ports found; enter a port name manually';

  @override
  String get commSerialPortPlaceholder => 'Select or enter serial port';

  @override
  String get commSerialPortSelectTooltip => 'Select serial port';

  @override
  String get commBaudRateInvalid => 'Enter a valid positive integer';

  @override
  String get commBaudRatePresetsTooltip => 'Common baud rates';

  @override
  String get commNoSavedParserProtocols =>
      'No saved Parser Protocols in the library. Save one in Protocol Editor first.';

  @override
  String get commSelectParserProtocolTitle => 'Select Parser Protocol';

  @override
  String get commHistoryRotatedToast =>
      'Some older history entries were rotated out';

  @override
  String get commHistoryScrollbarSemantics => 'Session history scrollbar';

  @override
  String commReadHistoryFailed(String error) {
    return 'Failed to read history: $error';
  }

  @override
  String commClearHistoryFailed(String error) {
    return 'Failed to clear history: $error';
  }

  @override
  String commFrameGapRangeError(int min, int max) {
    return 'Enter an integer between $min and $max';
  }

  @override
  String get commPausedBadge => 'Paused';

  @override
  String commPausedBadgeWithCount(int count) {
    return 'Paused +$count';
  }

  @override
  String get commJumpToLatest => 'Live Tail';

  @override
  String get commSearchHexPlaceholder => 'HEX e.g. AA 55';

  @override
  String get commSearchHistoryPlaceholder => 'Search history…';

  @override
  String get commSearchMatchModeTooltip => 'Match mode';

  @override
  String get commSearchDirectionTooltip => 'Direction filter';

  @override
  String get commCopyNoBytes => 'No bytes available to copy in selection';

  @override
  String commCopiedBytesToast(int count, String format) {
    return 'Copied $count byte(s) ($format)';
  }

  @override
  String get commFormatText => 'Text';

  @override
  String get commFormatHexAscii => 'HEX + ASCII (Side-by-Side)';

  @override
  String get commMenuFindShortcut => 'Find (Ctrl+Shift+F)';

  @override
  String get commMenuPauseDisplay => 'Pause Display';

  @override
  String commMenuPauseDisplayBacklog(int count) {
    return 'Pause Display (+$count)';
  }

  @override
  String get commMenuDisplayFormat => 'Display Format';

  @override
  String get commMenuTextEncoding => 'Text Encoding';

  @override
  String get commMenuFramingMode => 'Framing';

  @override
  String get commMenuSelectParserProtocol => 'Select Parser Protocol…';

  @override
  String get commMenuTimeoutLabel => 'Timeout';

  @override
  String get commMenuViewOptions => 'View Options';

  @override
  String get commMenuWordWrap => 'Word Wrap';

  @override
  String get commMenuHideReceive => 'Hide RX';

  @override
  String get commMenuFollowLatest => 'Live Tail';

  @override
  String get commMenuClearSession => 'Clear Session';

  @override
  String commExportDoneToast(int bytes) {
    return 'Export completed ($bytes B)';
  }

  @override
  String commExportFailedToast(String error) {
    return 'Export failed: $error';
  }

  @override
  String get commMenuSessionMode => 'Session Mode';

  @override
  String get commMenuGutter => 'Gutter';

  @override
  String get commMenuGutterBlank => 'Blank';

  @override
  String get commMenuGutterLineNo => 'Line Numbers';

  @override
  String get commMenuGutterSymbol => 'Symbols';

  @override
  String get commMenuGutterArrows => 'Use RX/TX Arrows';

  @override
  String get commMenuGutterTimestamp => 'Timestamp';

  @override
  String get commMenuGutterTimestampMs => 'Show Milliseconds';

  @override
  String get commMenuGutterWidePadding => 'Wide Left Padding';

  @override
  String get commMenuFontZoom => 'Font Size';

  @override
  String get commMenuZoomIn => 'Zoom In';

  @override
  String get commMenuZoomOut => 'Zoom Out';

  @override
  String get commMenuZoomReset => 'Reset Zoom';

  @override
  String get commMenuRecoverHistory => 'Recover History';

  @override
  String get commMenuSessionLayout => 'Session Layout';

  @override
  String get commMenuFocusMode => 'Focus Mode (F11)';

  @override
  String get commMenuSplitRight => 'Split Right';

  @override
  String get commMenuSplitDown => 'Split Down';

  @override
  String get commMenuMergeGroups => 'Merge Groups';

  @override
  String commProtocolLogSavedPath(String path) {
    return 'Saved to: $path';
  }

  @override
  String commProtocolLogReason(String reason) {
    return 'Status: $reason';
  }

  @override
  String get commProtocolLogCopied => 'Protocol log copied';

  @override
  String get commProtocolLogTitle => 'Protocol Log';

  @override
  String get commProtocolLogCopyTooltip => 'Copy log';

  @override
  String get commProtocolLogCloseTooltip => 'Close protocol log';

  @override
  String get commProtocolLogEmptyIdle =>
      'No protocol logs yet; start a transfer to stream output here';

  @override
  String get commProtocolLogEmptyRunning =>
      'No log output for current task yet';

  @override
  String get commProtocolLogJumpTooltip =>
      'Double-click to jump to this timestamp';

  @override
  String rttControlFailed(String error) {
    return 'RTT control failed: $error';
  }

  @override
  String get rttAllLabel => 'All';

  @override
  String rttTerminalCount(int count) {
    return '$count VT';
  }

  @override
  String get rttSourceUnconfirmed => '[RTT source unconfirmed]';

  @override
  String get rttSelectUp => 'Up channel';

  @override
  String get rttSelectDown => 'Down channel';

  @override
  String get rttReadOnly => 'Read only. No usable down channel selected.';

  @override
  String get rttUpUnavailable =>
      'Up channel unavailable. Select another channel.';

  @override
  String get rttSwitchPending => 'Switching channels. Please wait.';

  @override
  String get rttUnconfirmed =>
      'RTT channels unconfirmed. Sending paused. Reconnect to continue.';

  @override
  String get rttChannelUnavailable => 'No channel available';

  @override
  String get rttSelectChannel => 'Select a channel';

  @override
  String get rttChannelsBusy =>
      'The connection is in use by a task or a bridge client. Try again later.';

  @override
  String get rttChannelRejected =>
      'The driver rejected the change. The current channels are unchanged.';

  @override
  String get rttPreferenceFailed =>
      'Could not save the release-on-blur preference';

  @override
  String rttResumeFailed(String error) {
    return 'Could not resume the probe: $error';
  }

  @override
  String rttReleaseFailed(String error) {
    return 'Could not release the probe: $error';
  }

  @override
  String get rttChannelsTitle => 'RTT Channels';

  @override
  String get rttChannel0Label => 'Ch0 · Terminal (Virtual Terminals)';

  @override
  String rttChannelRawLabel(int index) {
    return 'Ch$index · Raw Channel';
  }

  @override
  String get rttVtFilterTitle => 'Virtual Terminal Filter (Ch0)';

  @override
  String rttVtFilterSelected(int count) {
    return 'Virtual Terminal Filter ($count selected)';
  }

  @override
  String get rttTargetControlTitle => 'Target Control';

  @override
  String get rttRescanCb => 'Rescan CB';

  @override
  String rttStopLocalServer(int port, int clients) {
    return 'Stop Local RTT Server :$port ($clients)';
  }

  @override
  String get rttStartLocalServer => 'Share Local RTT Server (:19021)';

  @override
  String rttVtSemantics(String label) {
    return 'Virtual Terminal $label';
  }

  @override
  String get rttToolbarTooltip =>
      'RTT Runtime Control (Channels / Virtual Terminals / Reset / Halt)';

  @override
  String rttToolbarSemantics(String label) {
    return 'RTT control menu $label';
  }

  @override
  String get rttPickerTitle => 'Select Target Device';

  @override
  String rttPickerSummary(String source, int count) {
    return '$source · $count device(s)';
  }

  @override
  String get rttPickerReloadTooltip => 'Reload device database';

  @override
  String get rttPickerAllVendors => 'All Vendors';

  @override
  String get rttPickerSearchPlaceholder =>
      'Filter device name (e.g. APM32F107 / STM32F4)';

  @override
  String get rttPickerAllCores => 'All Cores';

  @override
  String get rttPickerColVendor => 'Vendor';

  @override
  String get rttPickerColDevice => 'Device';

  @override
  String get rttPickerColCore => 'Core';

  @override
  String get rttPickerLoading => 'Loading device database…';

  @override
  String get rttPickerLoadFailed => 'Failed to load';

  @override
  String rttPickerMatchedCount(int matched, int total, String selected) {
    return 'Matched $matched / $total device(s)$selected';
  }

  @override
  String rttPickerSelectedSuffix(String name) {
    return ' · Selected: $name';
  }

  @override
  String get rttPickerLoadErrorTitle => 'Unable to load device list';

  @override
  String get rttPickerEmptyTitle => 'No matching devices';

  @override
  String get rttPickerEmptyDesc =>
      'Adjust vendor, core, or search query, or enter the device name manually in the form';

  @override
  String get connProtoTcpClient => 'TCP Client';

  @override
  String get connProtoTcpServer => 'TCP Server';

  @override
  String connSerialPrefix(String text) {
    return 'Serial · $text';
  }

  @override
  String get connSerialManual => 'Serial · Manual Entry';

  @override
  String connNicPrefix(String text) {
    return 'Network · $text';
  }

  @override
  String get connSerialInterface => 'Serial Interface';

  @override
  String get connNicInterface => 'Network Interface';

  @override
  String get connRefreshInterfacesTooltip => 'Refresh interfaces';

  @override
  String connLocalPortRangeError(String protocol) {
    return '$protocol local port must be between 0 and 65535';
  }

  @override
  String connFieldRequired(String label) {
    return 'Please enter $label';
  }

  @override
  String get connFieldIntegerRequired => 'Enter an integer';

  @override
  String get connInterfaceProtocol => 'Interface Protocol';

  @override
  String get connSectionBusAttributes => 'Bus Parameters';

  @override
  String get connFieldSerialPort => 'Serial Port';

  @override
  String get connFieldSerialPortHint => 'e.g. COM3';

  @override
  String get connFieldBaudRate => 'Baud Rate';

  @override
  String get connFieldDataBits => 'Data Bits';

  @override
  String get connFieldStopBits => 'Stop Bits';

  @override
  String get connFieldParity => 'Parity';

  @override
  String get connFieldFlowControl => 'Flow Control';

  @override
  String get connSectionLinkParams => 'Connection Parameters';

  @override
  String get connFieldLocalIp => 'Local IP';

  @override
  String get connFieldAutoSelect => 'Auto';

  @override
  String get connFieldLocalPortAuto => 'Local Port (0 or empty for auto)';

  @override
  String get connFieldRemoteHost => 'Remote Host';

  @override
  String get connFieldRemotePort => 'Remote Port';

  @override
  String get connFieldAutoReconnect => 'Auto Reconnect';

  @override
  String get connFieldUdpBroadcast => 'UDP Broadcast';

  @override
  String get connFieldDestHost => 'Destination Host';

  @override
  String get connFieldDestPort => 'Destination Port';

  @override
  String get connFieldSessionNameOptional => 'Session Name (Optional)';

  @override
  String get connFieldSessionNameHint => 'Leave empty to use interface name';

  @override
  String get connTabSerial => 'Serial';

  @override
  String get connTabNetwork => 'Network';

  @override
  String get rttSectionBackend => 'RTT Backend';

  @override
  String get rttHintDetectingDll => '(Detecting local DLL…)';

  @override
  String rttHintDllDetected(String version) {
    return '(Recommended · DLL detected$version)';
  }

  @override
  String get rttHintDllNotFound => '(Local DLL not found)';

  @override
  String get rttHintDetecting => '(Detecting…)';

  @override
  String rttHintProbesReady(int count) {
    return '(Ready · $count probe(s))';
  }

  @override
  String get rttHintSidecarMissing => '(Sidecar not found)';

  @override
  String get rttFieldBackendMode => 'Backend';

  @override
  String get rttBackendTcpServerDetail =>
      'Local RTT Server (TCP · IDE Coexistence)';

  @override
  String get rttRefreshProbeStatusTooltip => 'Refresh probe and DLL status';

  @override
  String get rttSectionLocalServerParams => 'Local RTT Server Parameters';

  @override
  String get rttSectionJlinkProbeTarget => 'J-Link Probe & Target';

  @override
  String get rttSectionProbeRsProbeTarget => 'probe-rs Probe & Target';

  @override
  String get rttFieldTargetDevice => 'Target Device';

  @override
  String get rttFieldTargetDeviceHint => 'e.g. STM32F407VG';

  @override
  String get rttPickDeviceTooltip => 'Pick target device from database';

  @override
  String get rttFieldProbeSerialOptional => 'Probe Serial (Optional)';

  @override
  String get rttFieldProbeSerialHint => 'Leave empty to connect first probe';

  @override
  String get rttFieldDebugInterface => 'Debug Interface';

  @override
  String get rttFieldDebugSpeed => 'Clock Speed';

  @override
  String get rttFieldJlinkDllPathOptional => 'JLink_x64.dll Path (Optional)';

  @override
  String rttFieldJlinkDllAutoDetected(String path) {
    return 'Auto-detected: $path';
  }

  @override
  String get rttFieldJlinkDllAutoHint =>
      'Leave empty to auto-detect from SEGGER install folder';

  @override
  String get rttFieldHotAttach => 'Hot attach (do not reset target on connect)';

  @override
  String get rttAutoFirstProbe => 'Auto-connect first available probe';

  @override
  String rttAutoFirstProbeCount(int count) {
    return 'Auto-connect first available probe ($count found)';
  }

  @override
  String rttProbeSelectedPrefix(String probe) {
    return 'Selected · $probe';
  }

  @override
  String get rttFieldDiscoveredProbes =>
      'Detected Probes (CMSIS-DAP / ST-Link / ESP-JTAG / WCH-Link)';

  @override
  String get rttProbeRsJlinkWarning =>
      'Note: Connecting J-Link via probe-rs requires Zadig WinUSB driver (which breaks Keil/Ozone). Use \"J-Link DLL (Direct)\" with official drivers.';

  @override
  String get rttAutoReconnectTcp =>
      'Auto-reconnect on disconnect (reattaches when IDE restarts RTT Server)';

  @override
  String get rttAutoReconnectUsb =>
      'Auto-reconnect on USB disconnect (reattaches on plug-in; flash/reset auto-recovers)';

  @override
  String get rttSectionControlBlockChannels => 'RTT Control Block & Channels';

  @override
  String get rttFieldCbLocation => 'Control Block Location (_SEGGER_RTT)';

  @override
  String get rttFieldUpChannel => 'Up Channel';

  @override
  String get rttFieldDownChannel => 'Down Channel';

  @override
  String get rttFieldCbAddressHex => 'Control Block Address (HEX)';

  @override
  String get rttFieldCbAddressHint => 'e.g. 0x20001240';

  @override
  String get rttFieldScanStartAddr => 'Scan Start Address';

  @override
  String get rttFieldScanSize => 'Scan Range Size';

  @override
  String get rttFieldElfPath => 'Firmware .elf Path';

  @override
  String get rttFieldElfPathHint => 'e.g. build/firmware.elf';

  @override
  String get rttElfServerNote =>
      'Resolves _SEGGER_RTT locally; server must support SetRTTAddr.';

  @override
  String get trafficChartNotReady =>
      'Chart canvas is not ready yet; please try again';

  @override
  String get trafficPngEncodeFailed => 'Failed to encode PNG image';

  @override
  String trafficExportedToast(String format, String size) {
    return 'Exported $format ($size)';
  }

  @override
  String get trafficBackTooltip => 'Back to data view (Esc)';

  @override
  String get trafficBackSemantics => 'Back to data view';

  @override
  String get trafficBackButton => 'Back';

  @override
  String get trafficTitle => 'Traffic Statistics';

  @override
  String trafficRangeSemantics(String preset) {
    return 'Time range $preset';
  }

  @override
  String get trafficAutoScaleTooltip =>
      'Auto-scales Y-axis to viewport peak when enabled; disable or hold Ctrl+Scroll to scale manually';

  @override
  String get trafficAutoScaleLabel => 'Auto Scale';

  @override
  String get trafficExportTooltip => 'Export traffic chart';

  @override
  String get trafficExportEmptyTooltip => 'No traffic data to export';

  @override
  String get trafficExportHtml => 'Interactive HTML Report (.html)';

  @override
  String get trafficExportPng => 'High-Res PNG Image (.png)';

  @override
  String get trafficExportCsv => 'Raw Sample Data (.csv)';

  @override
  String get trafficExporting => 'Exporting…';

  @override
  String get trafficTotalRx => 'Total RX';

  @override
  String get trafficTotalTx => 'Total TX';

  @override
  String trafficFramesCount(int count) {
    return '$count frame(s)';
  }

  @override
  String get trafficPeakRate => 'Peak Rate';

  @override
  String get trafficAvgRate => 'Avg Rate';

  @override
  String trafficAvgRateDuration(int sec) {
    return 'Avg Rate (${sec}s)';
  }

  @override
  String get trafficEmptyTitle => 'No traffic data';

  @override
  String get trafficEmptyDesc =>
      'Live throughput curves will appear once data is sent or received';

  @override
  String trafficToggleCurveSemantics(String label) {
    return 'Toggle $label curve';
  }

  @override
  String get termReadOnlyTransferToast =>
      'Protocol transfer task holds exclusive TX access; terminal is read-only';

  @override
  String get termDisconnectedToast =>
      'Connection is closed; click Connect first';

  @override
  String get termSendFailed => 'Send failed';

  @override
  String termCopiedCharsToast(int count) {
    return 'Copied $count character(s)';
  }

  @override
  String get termMultilinePasteTitle => 'Confirm Multi-line Paste';

  @override
  String termMultilinePasteContent(int count) {
    return 'Clipboard contains newlines ($count characters). Without bracketed paste mode, multiple commands may execute immediately. Continue?';
  }

  @override
  String get termContinuePaste => 'Paste Anyway';

  @override
  String get termExportPlainLabel => 'Plain Text';

  @override
  String get termExportVtLabel => 'ANSI/VT Log';

  @override
  String get termExportHtmlLabel => 'HTML Document';

  @override
  String get termExportEmptyToast => 'No terminal content to export';

  @override
  String termExportedToToast(String path) {
    return 'Exported to $path';
  }

  @override
  String get termInitFailedTitle => 'Terminal engine failed to initialize';

  @override
  String get termUnknownError => 'Unknown error';

  @override
  String get termSwitchToDebug => 'Switch to Debug Mode';

  @override
  String get termSearchPlaceholder => 'Search terminal history…';

  @override
  String get termSearchPrevTooltip => 'Previous match (older)';

  @override
  String get termSearchNextTooltip => 'Next match (newer)';

  @override
  String termJumpToLatestBelow(int lines) {
    return 'Live Tail ($lines line(s) below)';
  }

  @override
  String get termMenuCopySelection => 'Copy Selection (Ctrl+Shift+C)';

  @override
  String get termMenuPaste => 'Paste (Ctrl+Shift+V)';

  @override
  String get termMenuOptions => 'Terminal Options';

  @override
  String get termMenuLocalEcho => 'Local Echo';

  @override
  String get termMenuImplicitCrOnLf => 'Implicit CR on LF';

  @override
  String get termMenuForceBracketedPaste => 'Force Bracketed Paste (DEC 2004)';

  @override
  String get termMenuSemanticHighlight => 'Semantic Keyword Highlight';

  @override
  String get termMenuEnterEol => 'Enter Line Ending';

  @override
  String get termMenuColumns => 'Terminal Columns';

  @override
  String get termMenuColsAuto => 'Fit Window';

  @override
  String get termMenuCols80 => 'Fixed 80 Cols';

  @override
  String get termMenuCols120 => 'Fixed 120 Cols';

  @override
  String get termMenuExportPlain => 'Export Plain Text (.txt)';

  @override
  String get termMenuExportVt => 'Export ANSI/VT Log (.log)';

  @override
  String get termMenuExportHtml => 'Export HTML (.html)';

  @override
  String get termMenuClearScreen => 'Clear Screen (Keep Scrollback)';

  @override
  String get termMenuResetTerminal => 'Reset Terminal (Clear All)';

  @override
  String qcCopySuffix(String name) {
    return '$name Copy';
  }

  @override
  String get qcClearTitle => 'Clear Quick Commands';

  @override
  String qcClearContent(int count) {
    return 'Clear all $count quick command(s)?';
  }

  @override
  String get qcSavedToast => 'Quick commands saved';

  @override
  String qcSaveFailedToast(String error) {
    return 'Failed to save quick commands: $error';
  }

  @override
  String get qcActionSend => 'Send';

  @override
  String qcActionCopyCount(int count) {
    return 'Copy ($count)';
  }

  @override
  String qcActionDeleteCount(int count) {
    return 'Delete ($count)';
  }

  @override
  String get qcNewTextCommand => 'Text Command…';

  @override
  String get qcNewHexCommand => 'HEX Command…';

  @override
  String get qcNewFileCommand => 'File Command…';

  @override
  String get qcFindEllipsis => 'Find…';

  @override
  String get qcSort => 'Sort';

  @override
  String get qcSortNameAsc => 'Name (A-Z)';

  @override
  String get qcSortNameDesc => 'Name (Z-A)';

  @override
  String get qcSortByKind => 'By Type';

  @override
  String get qcImportEllipsis => 'Import…';

  @override
  String get qcExportEllipsis => 'Export…';

  @override
  String get qcNoAvailableInterfaces =>
      'No active interfaces (connect a session first)';

  @override
  String qcAllAvailableInterfaces(int count) {
    return 'All Active Interfaces ($count)';
  }

  @override
  String get qcNoFileSelected => '(No file selected)';

  @override
  String qcBatchInfo(int delayMs, int repeatCount) {
    return 'Delay ${delayMs}ms · Repeat ${repeatCount}x';
  }

  @override
  String get qcProtocolDeleted => 'No protocol selected (deleted)';

  @override
  String get qcColKind => 'Type';

  @override
  String get qcColDelay => 'Delay';

  @override
  String get qcColRepeat => 'Repeat';

  @override
  String get qcColData => 'Data';

  @override
  String get qcFilterPlaceholder => 'Filter';

  @override
  String get qcClearFilterSemantics => 'Clear Filter';

  @override
  String get qcDisableAllTooltip => 'Disable All';

  @override
  String get qcEnableAllTooltip => 'Enable All';

  @override
  String get qcEmptyList => 'No quick commands';

  @override
  String get qcNoMatching => 'No matching commands';

  @override
  String get qcCreateCommand => 'New Quick Command';

  @override
  String qcDelayCellTooltip(int delayMs) {
    return 'Delay $delayMs ms after send (double-click to edit)';
  }

  @override
  String qcRepeatCellTooltip(int repeatCount) {
    return 'Repeat ${repeatCount}x (double-click to edit)';
  }

  @override
  String get qcSelectInterfaceFirstTooltip =>
      'Select at least one active interface at the bottom first';

  @override
  String qcSendNamedTooltip(String name) {
    return 'Send \"$name\"';
  }

  @override
  String get qcSendFileWithProtocolTooltip => 'Send file via protocol';

  @override
  String get qcSendToSelectedTooltip => 'Send to selected interfaces';

  @override
  String get qcModeSingle => 'Once';

  @override
  String get qcModeLoop => 'Loop';

  @override
  String qcSelectedInterfacesTooltip(String names) {
    return 'Selected interfaces: $names';
  }

  @override
  String get qcSelectTargetInterfacesTooltip =>
      'Click to select target interfaces (required to send)';

  @override
  String qcInterfaceCount(int count) {
    return 'Targets $count';
  }

  @override
  String get qcSelectOneInterfaceTooltip =>
      'Select at least one active interface first';

  @override
  String get qcStopBatchTooltip => 'Stop batch send';

  @override
  String get qcStartBatchTooltip => 'Start batch send';

  @override
  String get qcStop => 'Stop';

  @override
  String get qcDelayRangeError =>
      'Delay must be an integer between 0 and 3600000';

  @override
  String get qcRepeatRangeError => 'Repeat count must be an integer >= 1';

  @override
  String get qcFilePathRequired => 'Select or enter a local file path';

  @override
  String get qcFileProtocolRequired =>
      'Select a file-send protocol from the library';

  @override
  String get qcHexFormatInvalid =>
      'Invalid HEX format; enter valid hex characters (0-9, A-F)';

  @override
  String get qcPayloadOrEolRequired =>
      'Enter payload data or check a line ending';

  @override
  String get qcKindText => 'Text';

  @override
  String get qcKindFile => 'File';

  @override
  String qcEditorEditTitle(String hint) {
    return 'Edit · $hint';
  }

  @override
  String get qcEditorAddTitle => 'Add Command';

  @override
  String get qcEditorNamePlaceholder =>
      'Name (optional; shows send icon if empty)';

  @override
  String get qcEditorFilePathPlaceholder => 'Local file path';

  @override
  String get qcEditorNoFileProtocols => 'No file-send protocols in library';

  @override
  String get qcEditorProtocolDeleted =>
      'Original protocol deleted; please reselect';

  @override
  String get qcEditorHexPlaceholder => 'HEX bytes (e.g. 42 4C 20 24)';

  @override
  String get qcEditorTextPlaceholder => 'Text payload to send';

  @override
  String get qcEditorDelayUnitTooltip => 'Unit: ms';

  @override
  String get qcJsonFileFilter => 'JSON Files';

  @override
  String get qcImportEmptyToast => 'No valid quick commands found in file';

  @override
  String get qcImportTitle => 'Import Quick Commands';

  @override
  String qcImportContent(int count) {
    return 'Found $count quick command(s). Choose how to import:';
  }

  @override
  String get qcImportAppend => 'Append to List';

  @override
  String get qcImportReplace => 'Replace Current List';

  @override
  String qcImportedToast(int count) {
    return 'Imported $count quick command(s)';
  }

  @override
  String qcImportFailedToast(String error) {
    return 'Import failed: $error';
  }

  @override
  String get qcExportConfirmButton => 'Export Quick Commands';

  @override
  String qcExportedToast(int count) {
    return 'Exported $count quick command(s)';
  }

  @override
  String get tagIconSquare => 'Square';

  @override
  String get tagIconCircle => 'Circle';

  @override
  String get tagIconTerminal => 'Terminal';

  @override
  String get tagIconSerial => 'Serial';

  @override
  String get tagIconChip => 'Chip';

  @override
  String get tagIconBoard => 'Dev Board';

  @override
  String get tagIconNetwork => 'Network';

  @override
  String get tagIconLan => 'LAN';

  @override
  String get tagIconSensor => 'Sensor';

  @override
  String get tagIconPower => 'Power';

  @override
  String get tagIconDebug => 'Debug';

  @override
  String get tagIconBookmark => 'Bookmark';

  @override
  String get tagFieldLabel => 'Session Tag';

  @override
  String get tagPickIconTooltip => 'Choose Tag Icon';

  @override
  String get tagPickColorTooltip => 'Open Color Picker';

  @override
  String get tagPickColorTitle => 'Choose Tag Color';

  @override
  String get sendBarKindFileSend => 'File Send';

  @override
  String get sendBarKindFileReceive => 'File Receive';

  @override
  String get sendBarKindInteraction => 'Protocol Interaction';

  @override
  String get sendBarSelectReceiveDir => 'Select Receive Directory';

  @override
  String get sendBarPhaseRunning => 'Running';

  @override
  String get sendBarPhaseSucceeded => 'Completed';

  @override
  String get sendBarPhaseFailed => 'Failed';

  @override
  String get sendBarPhaseCancelled => 'Stopped';

  @override
  String get sendBarPhaseNotExecuted => 'Not Run';

  @override
  String get sendBarKindShortSend => 'Send';

  @override
  String get sendBarKindShortReceive => 'Receive';

  @override
  String get sendBarKindShortInteraction => 'Interact';

  @override
  String sendBarTransferDetailTitle(String protocolName) {
    return 'File Transfer · $protocolName';
  }

  @override
  String sendBarDetailFile(String fileName) {
    return 'File: $fileName';
  }

  @override
  String get sendBarLoopIntervalInvalid =>
      'Enter a valid integer in milliseconds';

  @override
  String sendBarSendToTitle(String name) {
    return 'Send to $name';
  }

  @override
  String get sendBarHexPlaceholder =>
      'Enter HEX bytes (e.g. 01 03 00 00 00 02; paste 0x01,0x03 and format)';

  @override
  String get sendBarTextPlaceholder =>
      'Enter message (Enter to send, Alt+Enter for newline)';

  @override
  String get sendBarNoLineEnding => 'No EOL';

  @override
  String sendBarToolsTransferTooltip(String kind) {
    return 'Send Tools (File Transfer · $kind)';
  }

  @override
  String sendBarLoopingStatus(int ms) {
    return 'Looping ${ms}ms';
  }

  @override
  String sendBarToolsTooltip(String summary) {
    return 'Send Tools ($summary)';
  }

  @override
  String sendBarMenuSendMode(String mode) {
    return 'Send Mode ($mode)';
  }

  @override
  String get sendBarStopTransfer => 'Stop Transfer';

  @override
  String get sendBarViewTransferDetails => 'View Transfer Details';

  @override
  String get sendBarClearTaskStatus => 'Clear Task Status';

  @override
  String sendBarMenuSendFormat(String format) {
    return 'Send Format ($format)';
  }

  @override
  String get sendBarFormatHex => 'Format HEX';

  @override
  String sendBarMenuLineEnding(String label) {
    return 'Line Ending ($label)';
  }

  @override
  String sendBarMenuChecksum(String label) {
    return 'Auto Checksum ($label)';
  }

  @override
  String get sendBarBuildFrameEllipsis => 'Build Frame…';

  @override
  String get sendBarMenuLoopRunning => 'Loop Send (Running)';

  @override
  String get sendBarMenuLoop => 'Loop Send';

  @override
  String get sendBarStopLoop => 'Stop Loop Send';

  @override
  String get sendBarStartLoop => 'Start Loop Send';

  @override
  String get sendBarLoopIntervalLabel => 'Loop Interval';

  @override
  String get sendBarMenuHistory => 'Send History';

  @override
  String sendBarMenuHistoryCount(int count) {
    return 'Send History ($count)';
  }

  @override
  String get sendBarNoHistory => 'No send history';

  @override
  String get sendBarClearInput => 'Clear Input';

  @override
  String get sendBarPickDir => 'Select Folder';

  @override
  String get sendBarPickFile => 'Select File';

  @override
  String get sendBarClearPathTooltip => 'Clear Path';

  @override
  String get sendBarReadyZero => 'Ready · 0%';

  @override
  String get sendBarRowTransferType => 'Transfer Type';

  @override
  String get sendBarLogButton => 'Log';

  @override
  String get sendBarCollapseLogTooltip => 'Hide Protocol Log';

  @override
  String get sendBarExpandLogTooltip => 'Show Protocol Log';

  @override
  String get sendBarRowInteractionProtocol => 'Interaction Protocol';

  @override
  String sendBarNoProtocolsForKind(String kind) {
    return 'No \"$kind\" interaction protocols in library';
  }

  @override
  String get sendBarRowSendFile => 'Send File';

  @override
  String get sendBarSendFileOptionalHint =>
      'Select or enter file to send (optional)';

  @override
  String get sendBarSendFileHint => 'Select or enter file to send';

  @override
  String get sendBarRowReceivePath => 'Receive Path';

  @override
  String get sendBarReceivePathOptionalHint =>
      'Select or enter output folder (optional)';

  @override
  String get sendBarReceivePathHint => 'Select or enter output folder';

  @override
  String get sendBarRowProgress => 'Progress';

  @override
  String get sendBarClickStopLoopTooltip => 'Click to stop loop send';

  @override
  String get sendBarTransferCollapsed => 'File transfer bar collapsed';

  @override
  String get sendBarSendCollapsed => 'Send bar collapsed';

  @override
  String sendBarLoopingStopBadge(int ms) {
    return 'Looping ${ms}ms · Stop';
  }

  @override
  String sendBarTransferringBytes(String bytes) {
    return 'Transferring $bytes';
  }

  @override
  String sendBarTransferringPercent(int percent) {
    return 'Transferring $percent%';
  }

  @override
  String get sendBarExpandTooltip => 'Expand Send Bar';

  @override
  String get sendBarActionReceiveFile => 'Receive File';

  @override
  String get sendBarActionRunProtocol => 'Run Protocol';

  @override
  String get sendBarStopCurrentTransferTooltip => 'Stop current file transfer';

  @override
  String get sendBarConnectFirstTooltip => 'Connect interface first';

  @override
  String get sendBarNoProtocolTooltip => 'No available protocol in library';

  @override
  String get sendBarSelectReceivePathFirst => 'Select receive path first';

  @override
  String get sendBarSelectSendFileFirst => 'Select file to send first';

  @override
  String sendBarStartTransferTooltip(String action) {
    return 'Start $action';
  }

  @override
  String get sendBarOpenInputDialogTooltip => 'Open Send Input Dialog';

  @override
  String get sendBarCollapseTooltip => 'Collapse Send Bar';

  @override
  String get sendBarBuildFrameTitle => 'Build Frame from Parser Protocol';

  @override
  String get sendBarParserProtocolLabel => 'Parser Protocol';

  @override
  String get sendBarMessageTypeLabel => 'Message Type';

  @override
  String sendBarBuildFrameError(String error) {
    return 'Frame error: $error';
  }

  @override
  String sendBarBuildFramePreview(int bytes, String hex) {
    return 'Preview (${bytes}B): $hex';
  }

  @override
  String get sendBarFillInputButton => 'Fill Input';

  @override
  String get sendBarDirectSendButton => 'Send Now';

  @override
  String get commFramingRaw => 'Raw Chunks';

  @override
  String get commFramingTimeout => 'Timeout';

  @override
  String get commFramingNewline => 'Line Break';

  @override
  String get commFramingProtocol => 'Protocol Parser';

  @override
  String get commExportJsonl => 'JSONL Raw Records (.jsonl)';

  @override
  String get commExportText => 'Readable Text Log (.txt)';

  @override
  String get commExportBinaryAll => 'Raw Binary (.bin All)';

  @override
  String get commExportBinaryRx => 'Raw Binary (.bin RX Only)';

  @override
  String get commSendModeData => 'Data Send';

  @override
  String get commSendModeFileTransfer => 'File Transfer';

  @override
  String get commChecksumNone => 'No Checksum';

  @override
  String get qcBatchLoopOnce => 'Run Once';

  @override
  String get qcBatchLoopInfinite => 'Loop Forever';

  @override
  String get commSearchKindRegex => 'Regex';

  @override
  String get commSearchDirRxOnly => 'RX Only';

  @override
  String get commSearchDirTxOnly => 'TX Only';

  @override
  String get trafficExportFilterHtml => 'HTML Document';

  @override
  String get trafficExportFilterPng => 'PNG Image';

  @override
  String get trafficExportFilterCsv => 'CSV File';
}
