import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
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

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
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
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In zh, this message translates to:
  /// **'CloveCOM'**
  String get appTitle;

  /// No description provided for @navGroupCommunication.
  ///
  /// In zh, this message translates to:
  /// **'设备通信'**
  String get navGroupCommunication;

  /// No description provided for @navGroupTools.
  ///
  /// In zh, this message translates to:
  /// **'开发工具'**
  String get navGroupTools;

  /// No description provided for @navModuleCommunication.
  ///
  /// In zh, this message translates to:
  /// **'接口通信'**
  String get navModuleCommunication;

  /// No description provided for @navModuleCh34x.
  ///
  /// In zh, this message translates to:
  /// **'CH34x 调试'**
  String get navModuleCh34x;

  /// No description provided for @navModuleToolbox.
  ///
  /// In zh, this message translates to:
  /// **'工具箱'**
  String get navModuleToolbox;

  /// No description provided for @navModuleProtocolEditor.
  ///
  /// In zh, this message translates to:
  /// **'协议编辑'**
  String get navModuleProtocolEditor;

  /// No description provided for @navModuleLua.
  ///
  /// In zh, this message translates to:
  /// **'Lua'**
  String get navModuleLua;

  /// No description provided for @commonOk.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get commonOk;

  /// No description provided for @commonCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get commonCancel;

  /// No description provided for @commonClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get commonClose;

  /// No description provided for @commonSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get commonSave;

  /// No description provided for @commonDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get commonDelete;

  /// No description provided for @commonClear.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get commonClear;

  /// No description provided for @commonReset.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get commonReset;

  /// No description provided for @commonImport.
  ///
  /// In zh, this message translates to:
  /// **'导入'**
  String get commonImport;

  /// No description provided for @commonExport.
  ///
  /// In zh, this message translates to:
  /// **'导出'**
  String get commonExport;

  /// No description provided for @commonRefresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get commonRefresh;

  /// No description provided for @commonCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get commonCopy;

  /// No description provided for @commonCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制'**
  String get commonCopied;

  /// No description provided for @commonSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get commonSearch;

  /// No description provided for @commonRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get commonRetry;

  /// No description provided for @commonApply.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get commonApply;

  /// No description provided for @commonCreate.
  ///
  /// In zh, this message translates to:
  /// **'新建'**
  String get commonCreate;

  /// No description provided for @commonEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get commonEdit;

  /// No description provided for @commonBrowse.
  ///
  /// In zh, this message translates to:
  /// **'浏览'**
  String get commonBrowse;

  /// No description provided for @settingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settingsTitle;

  /// No description provided for @settingsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'应用设置'**
  String get settingsTooltip;

  /// No description provided for @settingsUpdateAvailableSemantics.
  ///
  /// In zh, this message translates to:
  /// **'有可用更新'**
  String get settingsUpdateAvailableSemantics;

  /// No description provided for @settingsSearchPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'搜索设置'**
  String get settingsSearchPlaceholder;

  /// No description provided for @settingsSearchClearTooltip.
  ///
  /// In zh, this message translates to:
  /// **'清空搜索'**
  String get settingsSearchClearTooltip;

  /// No description provided for @settingsSearchResultsTitle.
  ///
  /// In zh, this message translates to:
  /// **'搜索结果'**
  String get settingsSearchResultsTitle;

  /// No description provided for @settingsNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配的设置'**
  String get settingsNoMatch;

  /// No description provided for @settingsWindowRestoreTooltip.
  ///
  /// In zh, this message translates to:
  /// **'还原设置窗口'**
  String get settingsWindowRestoreTooltip;

  /// No description provided for @settingsWindowMaximizeTooltip.
  ///
  /// In zh, this message translates to:
  /// **'最大化设置窗口'**
  String get settingsWindowMaximizeTooltip;

  /// No description provided for @settingsCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭设置'**
  String get settingsCloseTooltip;

  /// No description provided for @settingsNavGeneral.
  ///
  /// In zh, this message translates to:
  /// **'通用'**
  String get settingsNavGeneral;

  /// No description provided for @settingsNavGeneralKeywords.
  ///
  /// In zh, this message translates to:
  /// **'通用 语言 界面语言 中文 英文 跟随系统 language locale english chinese general'**
  String get settingsNavGeneralKeywords;

  /// No description provided for @settingsNavAppearance.
  ///
  /// In zh, this message translates to:
  /// **'外观'**
  String get settingsNavAppearance;

  /// No description provided for @settingsNavAppearanceKeywords.
  ///
  /// In zh, this message translates to:
  /// **'主题 配色 浅色 深色 系统 明暗模式 自定义 导入 导出 JSON theme appearance light dark custom'**
  String get settingsNavAppearanceKeywords;

  /// No description provided for @settingsNavAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsNavAbout;

  /// No description provided for @settingsNavAboutKeywords.
  ///
  /// In zh, this message translates to:
  /// **'CloveCOM 版本 自动检查更新 间隔 下载 安装 软件更新 链接 更新日志 GitHub 项目主页 about version update changelog'**
  String get settingsNavAboutKeywords;

  /// No description provided for @settingsGeneralGroupLanguage.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get settingsGeneralGroupLanguage;

  /// No description provided for @settingsGeneralLanguageTitle.
  ///
  /// In zh, this message translates to:
  /// **'界面语言'**
  String get settingsGeneralLanguageTitle;

  /// No description provided for @settingsGeneralLanguageDetail.
  ///
  /// In zh, this message translates to:
  /// **'切换后即时生效；选择“跟随系统”时，中文系统显示简体中文，其余回退为 English'**
  String get settingsGeneralLanguageDetail;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageZh.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get settingsLanguageZh;

  /// No description provided for @settingsLanguageEn.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get settingsLanguageEn;

  /// No description provided for @rttBackendJlinkDll.
  ///
  /// In zh, this message translates to:
  /// **'J-Link DLL 直连'**
  String get rttBackendJlinkDll;

  /// No description provided for @rttBackendProbeRs.
  ///
  /// In zh, this message translates to:
  /// **'probe-rs 多探针'**
  String get rttBackendProbeRs;

  /// No description provided for @rttBackendTcpServer.
  ///
  /// In zh, this message translates to:
  /// **'本地 RTT Server (TCP)'**
  String get rttBackendTcpServer;

  /// No description provided for @rttControlBlockModeAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动扫描 RAM'**
  String get rttControlBlockModeAuto;

  /// No description provided for @rttControlBlockModeRange.
  ///
  /// In zh, this message translates to:
  /// **'指定扫描区间'**
  String get rttControlBlockModeRange;

  /// No description provided for @rttControlBlockModeExact.
  ///
  /// In zh, this message translates to:
  /// **'固定地址'**
  String get rttControlBlockModeExact;

  /// No description provided for @rttControlBlockModeElf.
  ///
  /// In zh, this message translates to:
  /// **'从 .elf 符号解析'**
  String get rttControlBlockModeElf;

  /// No description provided for @luaCategoryInteraction.
  ///
  /// In zh, this message translates to:
  /// **'交互协议'**
  String get luaCategoryInteraction;

  /// No description provided for @luaCategoryGeneral.
  ///
  /// In zh, this message translates to:
  /// **'通用脚本'**
  String get luaCategoryGeneral;

  /// No description provided for @interfaceKindSerial.
  ///
  /// In zh, this message translates to:
  /// **'串口'**
  String get interfaceKindSerial;

  /// No description provided for @interfaceKindNic.
  ///
  /// In zh, this message translates to:
  /// **'网卡'**
  String get interfaceKindNic;

  /// No description provided for @interfaceKindRtt.
  ///
  /// In zh, this message translates to:
  /// **'RTT 调试'**
  String get interfaceKindRtt;

  /// No description provided for @udpModeUnicast.
  ///
  /// In zh, this message translates to:
  /// **'单播'**
  String get udpModeUnicast;

  /// No description provided for @udpModeBroadcast.
  ///
  /// In zh, this message translates to:
  /// **'广播'**
  String get udpModeBroadcast;

  /// No description provided for @linkStateConnecting.
  ///
  /// In zh, this message translates to:
  /// **'连接中'**
  String get linkStateConnecting;

  /// No description provided for @linkStateConnected.
  ///
  /// In zh, this message translates to:
  /// **'已连接'**
  String get linkStateConnected;

  /// No description provided for @linkStateRetrying.
  ///
  /// In zh, this message translates to:
  /// **'重连中'**
  String get linkStateRetrying;

  /// No description provided for @linkStateDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'未连接'**
  String get linkStateDisconnected;

  /// No description provided for @coreErrConnectionIdEmpty.
  ///
  /// In zh, this message translates to:
  /// **'连接标识不能为空'**
  String get coreErrConnectionIdEmpty;

  /// No description provided for @coreErrConnectionNameEmpty.
  ///
  /// In zh, this message translates to:
  /// **'连接名称不能为空'**
  String get coreErrConnectionNameEmpty;

  /// No description provided for @coreErrFlowControlInvalid.
  ///
  /// In zh, this message translates to:
  /// **'流控模式无效'**
  String get coreErrFlowControlInvalid;

  /// No description provided for @coreErrUdpPeerInvalid.
  ///
  /// In zh, this message translates to:
  /// **'UDP 固定对端必须包含有效地址和端口'**
  String get coreErrUdpPeerInvalid;

  /// No description provided for @coreErrSerialConfigInvalid.
  ///
  /// In zh, this message translates to:
  /// **'串口配置无效'**
  String get coreErrSerialConfigInvalid;

  /// No description provided for @coreErrNetworkConfigInvalid.
  ///
  /// In zh, this message translates to:
  /// **'网络地址或端口无效'**
  String get coreErrNetworkConfigInvalid;

  /// No description provided for @coreErrHexParseInvalid.
  ///
  /// In zh, this message translates to:
  /// **'HEX 格式无效'**
  String get coreErrHexParseInvalid;

  /// No description provided for @coreErrProtocolInUse.
  ///
  /// In zh, this message translates to:
  /// **'协议正在被运行中的任务使用，无法删除'**
  String get coreErrProtocolInUse;

  /// No description provided for @windowCollapseNav.
  ///
  /// In zh, this message translates to:
  /// **'收起导航'**
  String get windowCollapseNav;

  /// No description provided for @windowExpandNav.
  ///
  /// In zh, this message translates to:
  /// **'展开导航'**
  String get windowExpandNav;

  /// No description provided for @windowResizeNavSemantics.
  ///
  /// In zh, this message translates to:
  /// **'调整导航栏宽度，双击复位'**
  String get windowResizeNavSemantics;

  /// No description provided for @windowMinimize.
  ///
  /// In zh, this message translates to:
  /// **'最小化'**
  String get windowMinimize;

  /// No description provided for @windowMaximize.
  ///
  /// In zh, this message translates to:
  /// **'最大化'**
  String get windowMaximize;

  /// No description provided for @windowRestore.
  ///
  /// In zh, this message translates to:
  /// **'还原'**
  String get windowRestore;

  /// No description provided for @windowClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get windowClose;

  /// No description provided for @dialogBarrierClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭对话框'**
  String get dialogBarrierClose;

  /// No description provided for @dialogNamePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'请输入名称'**
  String get dialogNamePlaceholder;

  /// No description provided for @themeModeSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get themeModeSystem;

  /// No description provided for @themeModeLight.
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get themeModeLight;

  /// No description provided for @themeModeDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeModeDark;

  /// No description provided for @themeGroupTitle.
  ///
  /// In zh, this message translates to:
  /// **'主题'**
  String get themeGroupTitle;

  /// No description provided for @themeModeTitle.
  ///
  /// In zh, this message translates to:
  /// **'明暗模式'**
  String get themeModeTitle;

  /// No description provided for @themeModeDetail.
  ///
  /// In zh, this message translates to:
  /// **'选择跟随系统时自动同步系统外观'**
  String get themeModeDetail;

  /// No description provided for @themeSchemeTitle.
  ///
  /// In zh, this message translates to:
  /// **'主题方案'**
  String get themeSchemeTitle;

  /// No description provided for @themeSchemeDetail.
  ///
  /// In zh, this message translates to:
  /// **'设置浅色、深色方案或管理自定义主题'**
  String get themeSchemeDetail;

  /// No description provided for @themeCustomTag.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get themeCustomTag;

  /// No description provided for @themeLightSection.
  ///
  /// In zh, this message translates to:
  /// **'浅色主题'**
  String get themeLightSection;

  /// No description provided for @themeDarkSection.
  ///
  /// In zh, this message translates to:
  /// **'深色主题'**
  String get themeDarkSection;

  /// No description provided for @themeImportJson.
  ///
  /// In zh, this message translates to:
  /// **'导入主题 JSON…'**
  String get themeImportJson;

  /// No description provided for @themeExportTemplate.
  ///
  /// In zh, this message translates to:
  /// **'导出当前主题模板…'**
  String get themeExportTemplate;

  /// No description provided for @themeOpenDir.
  ///
  /// In zh, this message translates to:
  /// **'打开主题目录'**
  String get themeOpenDir;

  /// No description provided for @themeReloadCustom.
  ///
  /// In zh, this message translates to:
  /// **'刷新自定义主题'**
  String get themeReloadCustom;

  /// No description provided for @themeFileGroupLabel.
  ///
  /// In zh, this message translates to:
  /// **'Winc 主题配置 (JSON)'**
  String get themeFileGroupLabel;

  /// No description provided for @themeImportedWithWarnings.
  ///
  /// In zh, this message translates to:
  /// **'已导入主题「{name}」（{count} 项字段告警）'**
  String themeImportedWithWarnings(String name, int count);

  /// No description provided for @themeImportedApplied.
  ///
  /// In zh, this message translates to:
  /// **'已导入并应用主题「{name}」'**
  String themeImportedApplied(String name);

  /// No description provided for @themeImportFailed.
  ///
  /// In zh, this message translates to:
  /// **'导入主题失败：{error}'**
  String themeImportFailed(String error);

  /// No description provided for @themeExportedTemplate.
  ///
  /// In zh, this message translates to:
  /// **'已导出主题模板「{name}」'**
  String themeExportedTemplate(String name);

  /// No description provided for @themeExportFailed.
  ///
  /// In zh, this message translates to:
  /// **'导出主题模板失败：{error}'**
  String themeExportFailed(String error);

  /// No description provided for @themeOpenDirFailed.
  ///
  /// In zh, this message translates to:
  /// **'打开主题目录失败：{error}'**
  String themeOpenDirFailed(String error);

  /// No description provided for @themeReloadedWithWarnings.
  ///
  /// In zh, this message translates to:
  /// **'主题已刷新，存在 {count} 项告警：{first}'**
  String themeReloadedWithWarnings(int count, String first);

  /// No description provided for @themeReloadedSuccess.
  ///
  /// In zh, this message translates to:
  /// **'自定义主题列表已刷新'**
  String get themeReloadedSuccess;

  /// No description provided for @themeTooltipSummary.
  ///
  /// In zh, this message translates to:
  /// **'外观：{name}（{mode}）'**
  String themeTooltipSummary(String name, String mode);

  /// No description provided for @aboutVersionLabel.
  ///
  /// In zh, this message translates to:
  /// **'版本 {version}'**
  String aboutVersionLabel(String version);

  /// No description provided for @aboutGroupUpdates.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get aboutGroupUpdates;

  /// No description provided for @aboutUpdatesUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前环境暂不支持应用更新。'**
  String get aboutUpdatesUnsupported;

  /// No description provided for @aboutGroupLinks.
  ///
  /// In zh, this message translates to:
  /// **'链接'**
  String get aboutGroupLinks;

  /// No description provided for @aboutLinkChangelog.
  ///
  /// In zh, this message translates to:
  /// **'更新日志'**
  String get aboutLinkChangelog;

  /// No description provided for @aboutLinkView.
  ///
  /// In zh, this message translates to:
  /// **'查看'**
  String get aboutLinkView;

  /// No description provided for @aboutOpenLinkFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开链接：{url}'**
  String aboutOpenLinkFailed(String url);

  /// No description provided for @updateAutoCheckTitle.
  ///
  /// In zh, this message translates to:
  /// **'自动检查更新'**
  String get updateAutoCheckTitle;

  /// No description provided for @updateAutoCheckEnabledDetail.
  ///
  /// In zh, this message translates to:
  /// **'启动时及每隔 {interval} 检查，有新版本时在状态栏提示'**
  String updateAutoCheckEnabledDetail(String interval);

  /// No description provided for @updateAutoCheckDisabledDetail.
  ///
  /// In zh, this message translates to:
  /// **'已关闭自动检查，仍可手动检查更新'**
  String get updateAutoCheckDisabledDetail;

  /// No description provided for @updateSoftwareTitle.
  ///
  /// In zh, this message translates to:
  /// **'软件更新'**
  String get updateSoftwareTitle;

  /// No description provided for @updateCheckButton.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get updateCheckButton;

  /// No description provided for @updateCheckingButton.
  ///
  /// In zh, this message translates to:
  /// **'正在检查…'**
  String get updateCheckingButton;

  /// No description provided for @updateDownloadButton.
  ///
  /// In zh, this message translates to:
  /// **'下载更新'**
  String get updateDownloadButton;

  /// No description provided for @updateRestartInstallButton.
  ///
  /// In zh, this message translates to:
  /// **'重启安装'**
  String get updateRestartInstallButton;

  /// No description provided for @updateStatusReady.
  ///
  /// In zh, this message translates to:
  /// **'版本 {version} 已通过校验，请保存工作后重启安装。'**
  String updateStatusReady(String version);

  /// No description provided for @updateStatusRestarting.
  ///
  /// In zh, this message translates to:
  /// **'正在重启并安装版本 {version}…'**
  String updateStatusRestarting(String version);

  /// No description provided for @updateStatusAvailable.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 {version}'**
  String updateStatusAvailable(String version);

  /// No description provided for @updateStatusDownloading.
  ///
  /// In zh, this message translates to:
  /// **'正在下载版本 {version}'**
  String updateStatusDownloading(String version);

  /// No description provided for @updateStatusChecking.
  ///
  /// In zh, this message translates to:
  /// **'正在检查新版本…'**
  String get updateStatusChecking;

  /// No description provided for @updateStatusManual.
  ///
  /// In zh, this message translates to:
  /// **'手动检查 CloveCOM 新版本'**
  String get updateStatusManual;

  /// No description provided for @updateStatusNoRelease.
  ///
  /// In zh, this message translates to:
  /// **'暂无可用的正式发行版。'**
  String get updateStatusNoRelease;

  /// No description provided for @updateStatusLatest.
  ///
  /// In zh, this message translates to:
  /// **'CloveCOM 已是最新版本'**
  String get updateStatusLatest;

  /// No description provided for @updateIntervalDisabled.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get updateIntervalDisabled;

  /// No description provided for @updateIntervalFiveMinutes.
  ///
  /// In zh, this message translates to:
  /// **'5 分钟'**
  String get updateIntervalFiveMinutes;

  /// No description provided for @updateIntervalSixHours.
  ///
  /// In zh, this message translates to:
  /// **'6 小时'**
  String get updateIntervalSixHours;

  /// No description provided for @updateIntervalDay.
  ///
  /// In zh, this message translates to:
  /// **'每天'**
  String get updateIntervalDay;

  /// No description provided for @updateIntervalWeek.
  ///
  /// In zh, this message translates to:
  /// **'每周'**
  String get updateIntervalWeek;

  /// No description provided for @updateErrNetwork.
  ///
  /// In zh, this message translates to:
  /// **'无法连接更新服务，请检查网络后重试。'**
  String get updateErrNetwork;

  /// No description provided for @updateErrFileSystem.
  ///
  /// In zh, this message translates to:
  /// **'无法保存更新安装包，请检查磁盘空间和权限后重试。'**
  String get updateErrFileSystem;

  /// No description provided for @updateErrLauncher.
  ///
  /// In zh, this message translates to:
  /// **'无法启动更新安装程序。'**
  String get updateErrLauncher;

  /// No description provided for @updateErrUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前环境不支持应用更新。'**
  String get updateErrUnsupported;

  /// No description provided for @updateErrGeneric.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请稍后重试。'**
  String get updateErrGeneric;

  /// No description provided for @updateActionDownloading.
  ///
  /// In zh, this message translates to:
  /// **'正在下载…'**
  String get updateActionDownloading;

  /// No description provided for @updateActionDownloadingPercent.
  ///
  /// In zh, this message translates to:
  /// **'下载 {percent}%'**
  String updateActionDownloadingPercent(int percent);

  /// No description provided for @updateActionRestart.
  ///
  /// In zh, this message translates to:
  /// **'重启'**
  String get updateActionRestart;

  /// No description provided for @updateActionRestarting.
  ///
  /// In zh, this message translates to:
  /// **'正在重启…'**
  String get updateActionRestarting;

  /// No description provided for @updateActionUpdate.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get updateActionUpdate;

  /// No description provided for @updateActionRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试更新'**
  String get updateActionRetry;

  /// No description provided for @updateReadyTooltip.
  ///
  /// In zh, this message translates to:
  /// **'保存工作后点击，退出应用并在后台安装新版，完成后自动重启。'**
  String get updateReadyTooltip;

  /// No description provided for @updateDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get updateDialogTitle;

  /// No description provided for @updateDialogIntervalTooltip.
  ///
  /// In zh, this message translates to:
  /// **'定时检查更新间隔'**
  String get updateDialogIntervalTooltip;

  /// No description provided for @updateDialogCurrentVersion.
  ///
  /// In zh, this message translates to:
  /// **'当前版本：{version}'**
  String updateDialogCurrentVersion(String version);

  /// No description provided for @updateDialogChecking.
  ///
  /// In zh, this message translates to:
  /// **'正在检查更新…'**
  String get updateDialogChecking;

  /// No description provided for @updateDialogNoRelease.
  ///
  /// In zh, this message translates to:
  /// **'当前暂无可用的正式发行版，请稍后再试。'**
  String get updateDialogNoRelease;

  /// No description provided for @updateDialogLatest.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本。'**
  String get updateDialogLatest;

  /// No description provided for @updateDialogFoundVersion.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本：{version}'**
  String updateDialogFoundVersion(String version);

  /// No description provided for @updateDialogDownloadHint.
  ///
  /// In zh, this message translates to:
  /// **'下载完成后可重启安装更新，请先保存工作。'**
  String get updateDialogDownloadHint;

  /// No description provided for @updateDialogReadyHint.
  ///
  /// In zh, this message translates to:
  /// **'安装包已下载并通过校验，等待重启。'**
  String get updateDialogReadyHint;

  /// No description provided for @updateDialogRecheck.
  ///
  /// In zh, this message translates to:
  /// **'重新检查'**
  String get updateDialogRecheck;

  /// No description provided for @commonSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get commonSelectAll;

  /// No description provided for @luaDocsTitle.
  ///
  /// In zh, this message translates to:
  /// **'Lua 文档'**
  String get luaDocsTitle;

  /// No description provided for @luaDocsTabApi.
  ///
  /// In zh, this message translates to:
  /// **'API 参考'**
  String get luaDocsTabApi;

  /// No description provided for @luaDocsTabGuide.
  ///
  /// In zh, this message translates to:
  /// **'编写指南'**
  String get luaDocsTabGuide;

  /// No description provided for @luaDocsTabPrompts.
  ///
  /// In zh, this message translates to:
  /// **'AI 提示词'**
  String get luaDocsTabPrompts;

  /// No description provided for @luaDocsCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭面板'**
  String get luaDocsCloseTooltip;

  /// No description provided for @luaDocsLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'Lua 文档加载失败，请重新打开面板'**
  String get luaDocsLoadFailed;

  /// No description provided for @luaDocsAllApi.
  ///
  /// In zh, this message translates to:
  /// **'全部 API 参考'**
  String get luaDocsAllApi;

  /// No description provided for @luaDocsAllGuide.
  ///
  /// In zh, this message translates to:
  /// **'全部编写指南'**
  String get luaDocsAllGuide;

  /// No description provided for @luaDocsAllPrompts.
  ///
  /// In zh, this message translates to:
  /// **'全部 AI 提示词'**
  String get luaDocsAllPrompts;

  /// No description provided for @luaDocsIntroApi.
  ///
  /// In zh, this message translates to:
  /// **'API 约定'**
  String get luaDocsIntroApi;

  /// No description provided for @luaDocsIntroGuide.
  ///
  /// In zh, this message translates to:
  /// **'使用概览'**
  String get luaDocsIntroGuide;

  /// No description provided for @luaDocsIntroPrompts.
  ///
  /// In zh, this message translates to:
  /// **'提示词说明'**
  String get luaDocsIntroPrompts;

  /// No description provided for @luaDocsCopyInteractionPromptTooltip.
  ///
  /// In zh, this message translates to:
  /// **'复制交互协议 AI 提示词'**
  String get luaDocsCopyInteractionPromptTooltip;

  /// No description provided for @luaDocsCopyGeneralPromptTooltip.
  ///
  /// In zh, this message translates to:
  /// **'复制通用脚本 AI 提示词'**
  String get luaDocsCopyGeneralPromptTooltip;

  /// No description provided for @luaDocsCopiedPrompt.
  ///
  /// In zh, this message translates to:
  /// **'已复制{category} AI 提示词'**
  String luaDocsCopiedPrompt(String category);

  /// No description provided for @luaDocsTransparencyLabel.
  ///
  /// In zh, this message translates to:
  /// **'透明度'**
  String get luaDocsTransparencyLabel;

  /// No description provided for @luaDocsTransparencyTooltip.
  ///
  /// In zh, this message translates to:
  /// **'拖动或滚轮调节面板透明度，点击“透明度”归零'**
  String get luaDocsTransparencyTooltip;

  /// No description provided for @editorCollapseReplace.
  ///
  /// In zh, this message translates to:
  /// **'收起替换'**
  String get editorCollapseReplace;

  /// No description provided for @editorExpandReplace.
  ///
  /// In zh, this message translates to:
  /// **'展开替换'**
  String get editorExpandReplace;

  /// No description provided for @editorFindPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'查找…'**
  String get editorFindPlaceholder;

  /// No description provided for @editorCaseSensitive.
  ///
  /// In zh, this message translates to:
  /// **'区分大小写'**
  String get editorCaseSensitive;

  /// No description provided for @editorRegex.
  ///
  /// In zh, this message translates to:
  /// **'正则表达式'**
  String get editorRegex;

  /// No description provided for @editorPrevMatch.
  ///
  /// In zh, this message translates to:
  /// **'上一处'**
  String get editorPrevMatch;

  /// No description provided for @editorNextMatch.
  ///
  /// In zh, this message translates to:
  /// **'下一处'**
  String get editorNextMatch;

  /// No description provided for @editorCloseFind.
  ///
  /// In zh, this message translates to:
  /// **'关闭查找 (Esc)'**
  String get editorCloseFind;

  /// No description provided for @editorReplacePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'替换为…'**
  String get editorReplacePlaceholder;

  /// No description provided for @editorReplace.
  ///
  /// In zh, this message translates to:
  /// **'替换'**
  String get editorReplace;

  /// No description provided for @editorReplaceAll.
  ///
  /// In zh, this message translates to:
  /// **'全部替换'**
  String get editorReplaceAll;

  /// No description provided for @luaTemplateGeneral.
  ///
  /// In zh, this message translates to:
  /// **'通用脚本'**
  String get luaTemplateGeneral;

  /// No description provided for @luaTemplateInteractionControl.
  ///
  /// In zh, this message translates to:
  /// **'交互协议 · 普通交互'**
  String get luaTemplateInteractionControl;

  /// No description provided for @luaTemplateInteractionFileSend.
  ///
  /// In zh, this message translates to:
  /// **'交互协议 · 文件发送'**
  String get luaTemplateInteractionFileSend;

  /// No description provided for @luaTemplateInteractionFileReceive.
  ///
  /// In zh, this message translates to:
  /// **'交互协议 · 文件接收'**
  String get luaTemplateInteractionFileReceive;

  /// No description provided for @luaFileFilterLabel.
  ///
  /// In zh, this message translates to:
  /// **'Lua 脚本'**
  String get luaFileFilterLabel;

  /// No description provided for @luaStatusSummary.
  ///
  /// In zh, this message translates to:
  /// **'Lua 脚本：{interactions} 个交互协议 · {generals} 个通用脚本{suffix}'**
  String luaStatusSummary(int interactions, int generals, String suffix);

  /// No description provided for @luaToastInteractionSaved.
  ///
  /// In zh, this message translates to:
  /// **'交互协议已保存'**
  String get luaToastInteractionSaved;

  /// No description provided for @luaToastGeneralSaved.
  ///
  /// In zh, this message translates to:
  /// **'通用脚本已保存'**
  String get luaToastGeneralSaved;

  /// No description provided for @luaToastValidationStale.
  ///
  /// In zh, this message translates to:
  /// **'本次校验已失效，请查看当前脚本的校验状态'**
  String get luaToastValidationStale;

  /// No description provided for @luaToastValidationPassed.
  ///
  /// In zh, this message translates to:
  /// **'校验通过：Lua 语法与脚本头部配置检查通过'**
  String get luaToastValidationPassed;

  /// No description provided for @luaToastValidationFailed.
  ///
  /// In zh, this message translates to:
  /// **'校验未通过：发现 {count} 项问题，详见下方诊断'**
  String luaToastValidationFailed(int count);

  /// No description provided for @luaToastValidationError.
  ///
  /// In zh, this message translates to:
  /// **'无法校验脚本：{error}'**
  String luaToastValidationError(String error);

  /// No description provided for @luaToastImportedInteraction.
  ///
  /// In zh, this message translates to:
  /// **'已识别为交互协议并导入草稿'**
  String get luaToastImportedInteraction;

  /// No description provided for @luaToastImportedGeneral.
  ///
  /// In zh, this message translates to:
  /// **'已导入为通用脚本草稿'**
  String get luaToastImportedGeneral;

  /// No description provided for @luaToastExported.
  ///
  /// In zh, this message translates to:
  /// **'脚本导出成功'**
  String get luaToastExported;

  /// No description provided for @luaDefaultGeneralName.
  ///
  /// In zh, this message translates to:
  /// **'新建通用脚本'**
  String get luaDefaultGeneralName;

  /// No description provided for @luaDefaultControlName.
  ///
  /// In zh, this message translates to:
  /// **'新建普通交互'**
  String get luaDefaultControlName;

  /// No description provided for @luaDefaultFileSendName.
  ///
  /// In zh, this message translates to:
  /// **'新建文件发送'**
  String get luaDefaultFileSendName;

  /// No description provided for @luaDefaultFileReceiveName.
  ///
  /// In zh, this message translates to:
  /// **'新建文件接收'**
  String get luaDefaultFileReceiveName;

  /// No description provided for @luaRenameInteractionTitle.
  ///
  /// In zh, this message translates to:
  /// **'交互协议名称'**
  String get luaRenameInteractionTitle;

  /// No description provided for @luaRenameGeneralTitle.
  ///
  /// In zh, this message translates to:
  /// **'通用脚本名称'**
  String get luaRenameGeneralTitle;

  /// No description provided for @luaDeleteInteractionTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除交互协议'**
  String get luaDeleteInteractionTitle;

  /// No description provided for @luaDeleteInteractionConfirm.
  ///
  /// In zh, this message translates to:
  /// **'交互协议「{name}」正在被引用，删除后引用方将同步清空绑定并提示重新选择，是否继续删除？'**
  String luaDeleteInteractionConfirm(String name);

  /// No description provided for @luaDeleteConfirmButton.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get luaDeleteConfirmButton;

  /// No description provided for @luaNewScript.
  ///
  /// In zh, this message translates to:
  /// **'新建脚本'**
  String get luaNewScript;

  /// No description provided for @luaImportScript.
  ///
  /// In zh, this message translates to:
  /// **'导入脚本'**
  String get luaImportScript;

  /// No description provided for @luaImportScriptTooltip.
  ///
  /// In zh, this message translates to:
  /// **'导入 .lua（自动按头部归类）'**
  String get luaImportScriptTooltip;

  /// No description provided for @luaExportScript.
  ///
  /// In zh, this message translates to:
  /// **'导出脚本'**
  String get luaExportScript;

  /// No description provided for @luaExportScriptTooltip.
  ///
  /// In zh, this message translates to:
  /// **'导出当前脚本'**
  String get luaExportScriptTooltip;

  /// No description provided for @luaEmptyInteractions.
  ///
  /// In zh, this message translates to:
  /// **'暂无交互协议'**
  String get luaEmptyInteractions;

  /// No description provided for @luaEmptyGenerals.
  ///
  /// In zh, this message translates to:
  /// **'暂无通用脚本'**
  String get luaEmptyGenerals;

  /// No description provided for @luaStateValidating.
  ///
  /// In zh, this message translates to:
  /// **'校验中'**
  String get luaStateValidating;

  /// No description provided for @luaStateRunnable.
  ///
  /// In zh, this message translates to:
  /// **'可运行'**
  String get luaStateRunnable;

  /// No description provided for @luaStatePendingValidation.
  ///
  /// In zh, this message translates to:
  /// **'待校验 / 不可运行'**
  String get luaStatePendingValidation;

  /// No description provided for @luaStateReferencedSuffix.
  ///
  /// In zh, this message translates to:
  /// **' · 已引用'**
  String get luaStateReferencedSuffix;

  /// No description provided for @luaStateRunning.
  ///
  /// In zh, this message translates to:
  /// **'运行中'**
  String get luaStateRunning;

  /// No description provided for @luaStateSyntaxError.
  ///
  /// In zh, this message translates to:
  /// **'语法错误 ({count})'**
  String luaStateSyntaxError(int count);

  /// No description provided for @luaRenameTooltip.
  ///
  /// In zh, this message translates to:
  /// **'重命名'**
  String get luaRenameTooltip;

  /// No description provided for @luaEmptyWorkspaceTitle.
  ///
  /// In zh, this message translates to:
  /// **'请选择或新建 Lua 脚本'**
  String get luaEmptyWorkspaceTitle;

  /// No description provided for @luaEmptyWorkspaceDesc.
  ///
  /// In zh, this message translates to:
  /// **'在左侧选择交互协议或通用脚本开始编辑'**
  String get luaEmptyWorkspaceDesc;

  /// No description provided for @luaRun.
  ///
  /// In zh, this message translates to:
  /// **'运行'**
  String get luaRun;

  /// No description provided for @luaStop.
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get luaStop;

  /// No description provided for @luaRunTooltip.
  ///
  /// In zh, this message translates to:
  /// **'直接运行当前草稿 (F5)'**
  String get luaRunTooltip;

  /// No description provided for @luaStopTooltip.
  ///
  /// In zh, this message translates to:
  /// **'停止运行'**
  String get luaStopTooltip;

  /// No description provided for @luaValidate.
  ///
  /// In zh, this message translates to:
  /// **'校验'**
  String get luaValidate;

  /// No description provided for @luaValidating.
  ///
  /// In zh, this message translates to:
  /// **'校验中…'**
  String get luaValidating;

  /// No description provided for @luaUndoTooltip.
  ///
  /// In zh, this message translates to:
  /// **'撤销 (Ctrl+Z)'**
  String get luaUndoTooltip;

  /// No description provided for @luaRedoTooltip.
  ///
  /// In zh, this message translates to:
  /// **'重做 (Ctrl+Y)'**
  String get luaRedoTooltip;

  /// No description provided for @luaFindReplaceTooltip.
  ///
  /// In zh, this message translates to:
  /// **'查找与替换 (Ctrl+F)'**
  String get luaFindReplaceTooltip;

  /// No description provided for @luaTabOutput.
  ///
  /// In zh, this message translates to:
  /// **'输出 ({count})'**
  String luaTabOutput(int count);

  /// No description provided for @luaTabDiagnostics.
  ///
  /// In zh, this message translates to:
  /// **'诊断 ({count})'**
  String luaTabDiagnostics(int count);

  /// No description provided for @luaCopyOutputTooltip.
  ///
  /// In zh, this message translates to:
  /// **'复制输出'**
  String get luaCopyOutputTooltip;

  /// No description provided for @luaCopiedOutputToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制控制台输出'**
  String get luaCopiedOutputToast;

  /// No description provided for @luaClearOutputTooltip.
  ///
  /// In zh, this message translates to:
  /// **'清空输出'**
  String get luaClearOutputTooltip;

  /// No description provided for @luaExpandPanelTooltip.
  ///
  /// In zh, this message translates to:
  /// **'展开面板'**
  String get luaExpandPanelTooltip;

  /// No description provided for @luaCollapsePanelTooltip.
  ///
  /// In zh, this message translates to:
  /// **'收起面板'**
  String get luaCollapsePanelTooltip;

  /// No description provided for @luaOutputEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'点击上方「运行」(F5) 执行当前通用脚本，输出将显示在此处'**
  String get luaOutputEmptyHint;

  /// No description provided for @luaDiagnosticsEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'未发现语法或配置问题'**
  String get luaDiagnosticsEmptyHint;

  /// No description provided for @protocolStatusSummary.
  ///
  /// In zh, this message translates to:
  /// **'协议库：{count} 个解析协议'**
  String protocolStatusSummary(int count);

  /// No description provided for @protocolDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除解析协议'**
  String get protocolDeleteTitle;

  /// No description provided for @protocolDeleteReferencedConfirm.
  ///
  /// In zh, this message translates to:
  /// **'解析协议「{name}」正在被通信会话引用，删除后相关会话将自动恢复默认显示，是否继续删除？'**
  String protocolDeleteReferencedConfirm(String name);

  /// No description provided for @protocolJsonFilter.
  ///
  /// In zh, this message translates to:
  /// **'协议 JSON'**
  String get protocolJsonFilter;

  /// No description provided for @protocolImportSuccess.
  ///
  /// In zh, this message translates to:
  /// **'协议已导入为新草稿，请保存后生效'**
  String get protocolImportSuccess;

  /// No description provided for @protocolImportFailed.
  ///
  /// In zh, this message translates to:
  /// **'导入协议失败：{error}'**
  String protocolImportFailed(String error);

  /// No description provided for @protocolExportSuccess.
  ///
  /// In zh, this message translates to:
  /// **'协议导出成功'**
  String get protocolExportSuccess;

  /// No description provided for @protocolExportFailed.
  ///
  /// In zh, this message translates to:
  /// **'导出协议失败：{error}'**
  String protocolExportFailed(String error);

  /// No description provided for @protocolEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂无协议'**
  String get protocolEmptyTitle;

  /// No description provided for @protocolEmptyDesc.
  ///
  /// In zh, this message translates to:
  /// **'点击左侧新建或导入解析协议'**
  String get protocolEmptyDesc;

  /// No description provided for @protocolListTitle.
  ///
  /// In zh, this message translates to:
  /// **'协议列表'**
  String get protocolListTitle;

  /// No description provided for @protocolNewButton.
  ///
  /// In zh, this message translates to:
  /// **'新建协议'**
  String get protocolNewButton;

  /// No description provided for @protocolImportButton.
  ///
  /// In zh, this message translates to:
  /// **'导入协议'**
  String get protocolImportButton;

  /// No description provided for @protocolExportButton.
  ///
  /// In zh, this message translates to:
  /// **'导出协议'**
  String get protocolExportButton;

  /// No description provided for @protocolTreeEmptyDesc.
  ///
  /// In zh, this message translates to:
  /// **'点击上方「新建协议」或「导入协议」开始编辑'**
  String get protocolTreeEmptyDesc;

  /// No description provided for @protocolNameRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入协议名称'**
  String get protocolNameRequired;

  /// No description provided for @protocolRenameTitle.
  ///
  /// In zh, this message translates to:
  /// **'重命名协议'**
  String get protocolRenameTitle;

  /// No description provided for @protocolCollapseMessages.
  ///
  /// In zh, this message translates to:
  /// **'折叠消息列表'**
  String get protocolCollapseMessages;

  /// No description provided for @protocolExpandMessages.
  ///
  /// In zh, this message translates to:
  /// **'展开消息列表'**
  String get protocolExpandMessages;

  /// No description provided for @protocolTagReferenced.
  ///
  /// In zh, this message translates to:
  /// **'已引用'**
  String get protocolTagReferenced;

  /// No description provided for @protocolNoMessageTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂无消息类型'**
  String get protocolNoMessageTitle;

  /// No description provided for @protocolNoMessageDesc.
  ///
  /// In zh, this message translates to:
  /// **'请点击上方「新增消息」后编辑协议字段结构'**
  String get protocolNoMessageDesc;

  /// No description provided for @protocolTabFrameStructure.
  ///
  /// In zh, this message translates to:
  /// **'帧结构'**
  String get protocolTabFrameStructure;

  /// No description provided for @protocolTabBinaryPreview.
  ///
  /// In zh, this message translates to:
  /// **'二进制预览'**
  String get protocolTabBinaryPreview;

  /// No description provided for @protocolMessageTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'消息类型：{name}'**
  String protocolMessageTypeLabel(String name);

  /// No description provided for @protocolAddMessage.
  ///
  /// In zh, this message translates to:
  /// **'新增消息'**
  String get protocolAddMessage;

  /// No description provided for @protocolCopyMessage.
  ///
  /// In zh, this message translates to:
  /// **'复制消息'**
  String get protocolCopyMessage;

  /// No description provided for @protocolRenameMessageTitle.
  ///
  /// In zh, this message translates to:
  /// **'重命名消息类型'**
  String get protocolRenameMessageTitle;

  /// No description provided for @protocolMessageNameRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入消息类型名称'**
  String get protocolMessageNameRequired;

  /// No description provided for @protocolDeleteMessageTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除消息类型'**
  String get protocolDeleteMessageTitle;

  /// No description provided for @protocolDeleteMessageConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认删除「{name}」？此修改将在保存整份协议后生效。'**
  String protocolDeleteMessageConfirm(String name);

  /// No description provided for @protocolStatusUnsaved.
  ///
  /// In zh, this message translates to:
  /// **'未保存'**
  String get protocolStatusUnsaved;

  /// No description provided for @protocolStatusSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get protocolStatusSaved;

  /// No description provided for @protocolDuplicateButton.
  ///
  /// In zh, this message translates to:
  /// **'复制为副本'**
  String get protocolDuplicateButton;

  /// No description provided for @protocolDuplicateSuffix.
  ///
  /// In zh, this message translates to:
  /// **'{name} 副本'**
  String protocolDuplicateSuffix(String name);

  /// No description provided for @protocolDiscardChanges.
  ///
  /// In zh, this message translates to:
  /// **'丢弃修改'**
  String get protocolDiscardChanges;

  /// No description provided for @protocolSaving.
  ///
  /// In zh, this message translates to:
  /// **'保存中…'**
  String get protocolSaving;

  /// No description provided for @protocolSaveButton.
  ///
  /// In zh, this message translates to:
  /// **'保存协议'**
  String get protocolSaveButton;

  /// No description provided for @protocolTestParse.
  ///
  /// In zh, this message translates to:
  /// **'测试解析'**
  String get protocolTestParse;

  /// No description provided for @protocolParseSucceeded.
  ///
  /// In zh, this message translates to:
  /// **'解析成功'**
  String get protocolParseSucceeded;

  /// No description provided for @protocolParseFailed.
  ///
  /// In zh, this message translates to:
  /// **'解析失败'**
  String get protocolParseFailed;

  /// No description provided for @protocolTestAllMessages.
  ///
  /// In zh, this message translates to:
  /// **'整份协议混合测试'**
  String get protocolTestAllMessages;

  /// No description provided for @protocolTestSelectedMessage.
  ///
  /// In zh, this message translates to:
  /// **'所选消息类型测试'**
  String get protocolTestSelectedMessage;

  /// No description provided for @protocolHexTestTitle.
  ///
  /// In zh, this message translates to:
  /// **'HEX 测试'**
  String get protocolHexTestTitle;

  /// No description provided for @protocolGenerateSample.
  ///
  /// In zh, this message translates to:
  /// **'生成样例'**
  String get protocolGenerateSample;

  /// No description provided for @protocolSampleFrameLabel.
  ///
  /// In zh, this message translates to:
  /// **'样例帧：'**
  String get protocolSampleFrameLabel;

  /// No description provided for @protocolParseResultSuccess.
  ///
  /// In zh, this message translates to:
  /// **'解析结果：成功（{count} 帧）'**
  String protocolParseResultSuccess(int count);

  /// No description provided for @protocolParseResultFailed.
  ///
  /// In zh, this message translates to:
  /// **'解析结果：失败（{count} 错误）'**
  String protocolParseResultFailed(int count);

  /// No description provided for @protocolFrameSummary.
  ///
  /// In zh, this message translates to:
  /// **'第 {index} 帧 · {type} · {bytes} 字节'**
  String protocolFrameSummary(int index, String type, int bytes);

  /// No description provided for @protocolAllFixedLength.
  ///
  /// In zh, this message translates to:
  /// **'全部定长'**
  String get protocolAllFixedLength;

  /// No description provided for @protocolFieldOffsetDetail.
  ///
  /// In zh, this message translates to:
  /// **'{name}：偏移 {offset}，长度 {size} B，值 {value}'**
  String protocolFieldOffsetDetail(
    String name,
    int offset,
    int size,
    String value,
  );

  /// No description provided for @protocolFieldLibraryTitle.
  ///
  /// In zh, this message translates to:
  /// **'字段库'**
  String get protocolFieldLibraryTitle;

  /// No description provided for @protocolFieldLibraryHint.
  ///
  /// In zh, this message translates to:
  /// **'点击字段添加到当前消息'**
  String get protocolFieldLibraryHint;

  /// No description provided for @protocolFieldLibraryExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开字段库'**
  String get protocolFieldLibraryExpand;

  /// No description provided for @protocolFieldLibraryCollapse.
  ///
  /// In zh, this message translates to:
  /// **'折叠字段库'**
  String get protocolFieldLibraryCollapse;

  /// No description provided for @protocolFieldGroupBasic.
  ///
  /// In zh, this message translates to:
  /// **'基础类型'**
  String get protocolFieldGroupBasic;

  /// No description provided for @protocolFieldGroupProtocol.
  ///
  /// In zh, this message translates to:
  /// **'协议字段'**
  String get protocolFieldGroupProtocol;

  /// No description provided for @protocolFieldAddFailed.
  ///
  /// In zh, this message translates to:
  /// **'字段添加失败：{error}'**
  String protocolFieldAddFailed(String error);

  /// No description provided for @protocolRoleHeader.
  ///
  /// In zh, this message translates to:
  /// **'帧头'**
  String get protocolRoleHeader;

  /// No description provided for @protocolRoleFrameId.
  ///
  /// In zh, this message translates to:
  /// **'帧标识'**
  String get protocolRoleFrameId;

  /// No description provided for @protocolRoleLength.
  ///
  /// In zh, this message translates to:
  /// **'长度'**
  String get protocolRoleLength;

  /// No description provided for @protocolRoleData.
  ///
  /// In zh, this message translates to:
  /// **'数据'**
  String get protocolRoleData;

  /// No description provided for @protocolRoleChecksum.
  ///
  /// In zh, this message translates to:
  /// **'校验'**
  String get protocolRoleChecksum;

  /// No description provided for @protocolRoleTail.
  ///
  /// In zh, this message translates to:
  /// **'帧尾'**
  String get protocolRoleTail;

  /// No description provided for @protocolRoleSkip.
  ///
  /// In zh, this message translates to:
  /// **'跳过'**
  String get protocolRoleSkip;

  /// No description provided for @protocolTypeUint.
  ///
  /// In zh, this message translates to:
  /// **'无符号整数'**
  String get protocolTypeUint;

  /// No description provided for @protocolTypeSint.
  ///
  /// In zh, this message translates to:
  /// **'有符号整数'**
  String get protocolTypeSint;

  /// No description provided for @protocolTypeFloat.
  ///
  /// In zh, this message translates to:
  /// **'浮点数'**
  String get protocolTypeFloat;

  /// No description provided for @protocolTypeBytes.
  ///
  /// In zh, this message translates to:
  /// **'字节数据'**
  String get protocolTypeBytes;

  /// No description provided for @protocolFieldAttrHeader.
  ///
  /// In zh, this message translates to:
  /// **'{label} 字段属性'**
  String protocolFieldAttrHeader(String label);

  /// No description provided for @protocolFieldDefaultName.
  ///
  /// In zh, this message translates to:
  /// **'默认名称：{name}'**
  String protocolFieldDefaultName(String name);

  /// No description provided for @protocolFieldRoleValue.
  ///
  /// In zh, this message translates to:
  /// **'角色：{role}'**
  String protocolFieldRoleValue(String role);

  /// No description provided for @protocolFieldDataTypeValue.
  ///
  /// In zh, this message translates to:
  /// **'数据类型：{type}'**
  String protocolFieldDataTypeValue(String type);

  /// No description provided for @protocolFieldSizeValue.
  ///
  /// In zh, this message translates to:
  /// **'长度：{size} 字节'**
  String protocolFieldSizeValue(int size);

  /// No description provided for @protocolFieldEndianValue.
  ///
  /// In zh, this message translates to:
  /// **'字节序：{endian}'**
  String protocolFieldEndianValue(String endian);

  /// No description provided for @protocolEndianLittle.
  ///
  /// In zh, this message translates to:
  /// **'小端'**
  String get protocolEndianLittle;

  /// No description provided for @protocolEndianBig.
  ///
  /// In zh, this message translates to:
  /// **'大端'**
  String get protocolEndianBig;

  /// No description provided for @protocolFieldScaleBiasValue.
  ///
  /// In zh, this message translates to:
  /// **'缩放：{scale}，偏移：{bias}'**
  String protocolFieldScaleBiasValue(String scale, String bias);

  /// No description provided for @protocolFieldFixedBytesValue.
  ///
  /// In zh, this message translates to:
  /// **'固定字节：{hex}'**
  String protocolFieldFixedBytesValue(String hex);

  /// No description provided for @protocolFieldPositionValue.
  ///
  /// In zh, this message translates to:
  /// **'定位方式：{mode}'**
  String protocolFieldPositionValue(String mode);

  /// No description provided for @protocolPositionFromEnd.
  ///
  /// In zh, this message translates to:
  /// **'从帧末尾定位'**
  String get protocolPositionFromEnd;

  /// No description provided for @protocolPositionSequential.
  ///
  /// In zh, this message translates to:
  /// **'按字段顺序定位'**
  String get protocolPositionSequential;

  /// No description provided for @protocolFieldSemanticValue.
  ///
  /// In zh, this message translates to:
  /// **'领域映射：{semantic}'**
  String protocolFieldSemanticValue(String semantic);

  /// No description provided for @protocolSelectFieldHint.
  ///
  /// In zh, this message translates to:
  /// **'选择字段查看属性'**
  String get protocolSelectFieldHint;

  /// No description provided for @protocolFieldPropertiesTitle.
  ///
  /// In zh, this message translates to:
  /// **'字段属性'**
  String get protocolFieldPropertiesTitle;

  /// No description provided for @protocolByteOffsetPending.
  ///
  /// In zh, this message translates to:
  /// **'待完善'**
  String get protocolByteOffsetPending;

  /// No description provided for @protocolByteOffsetValue.
  ///
  /// In zh, this message translates to:
  /// **'字节偏移：{offset}'**
  String protocolByteOffsetValue(String offset);

  /// No description provided for @protocolFieldNameLabel.
  ///
  /// In zh, this message translates to:
  /// **'字段名称'**
  String get protocolFieldNameLabel;

  /// No description provided for @protocolDataTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'数据类型'**
  String get protocolDataTypeLabel;

  /// No description provided for @protocolFieldRoleLabel.
  ///
  /// In zh, this message translates to:
  /// **'字段角色'**
  String get protocolFieldRoleLabel;

  /// No description provided for @protocolLengthBytesLabel.
  ///
  /// In zh, this message translates to:
  /// **'长度（字节）'**
  String get protocolLengthBytesLabel;

  /// No description provided for @protocolAutoLengthValue.
  ///
  /// In zh, this message translates to:
  /// **'自动长度：{formula}'**
  String protocolAutoLengthValue(String formula);

  /// No description provided for @protocolSampleValueLabel.
  ///
  /// In zh, this message translates to:
  /// **'样例值'**
  String get protocolSampleValueLabel;

  /// No description provided for @protocolFixedBytesHexLabel.
  ///
  /// In zh, this message translates to:
  /// **'固定字节 (HEX)'**
  String get protocolFixedBytesHexLabel;

  /// No description provided for @protocolEndianLabel.
  ///
  /// In zh, this message translates to:
  /// **'字节序'**
  String get protocolEndianLabel;

  /// No description provided for @protocolScaleLabel.
  ///
  /// In zh, this message translates to:
  /// **'缩放'**
  String get protocolScaleLabel;

  /// No description provided for @protocolBiasLabel.
  ///
  /// In zh, this message translates to:
  /// **'偏移量'**
  String get protocolBiasLabel;

  /// No description provided for @protocolDescriptionLabel.
  ///
  /// In zh, this message translates to:
  /// **'描述'**
  String get protocolDescriptionLabel;

  /// No description provided for @protocolCoverageNoAuto.
  ///
  /// In zh, this message translates to:
  /// **'无需自动计算（全部定长）'**
  String get protocolCoverageNoAuto;

  /// No description provided for @protocolCoverageTitle.
  ///
  /// In zh, this message translates to:
  /// **'长度覆盖范围'**
  String get protocolCoverageTitle;

  /// No description provided for @protocolCoverageStart.
  ///
  /// In zh, this message translates to:
  /// **'覆盖起始字段'**
  String get protocolCoverageStart;

  /// No description provided for @protocolCoverageEnd.
  ///
  /// In zh, this message translates to:
  /// **'覆盖结束字段'**
  String get protocolCoverageEnd;

  /// No description provided for @protocolCoverageAutoField.
  ///
  /// In zh, this message translates to:
  /// **'自动长度字段（bytes，可选）'**
  String get protocolCoverageAutoField;

  /// No description provided for @protocolCoverageHint.
  ///
  /// In zh, this message translates to:
  /// **'全部定长时无需自动计算；选择一个变长数据段后，其类型设为 bytes，长度由 Length 减去范围内其余字段长度得到。样例值填写 HEX 字节。'**
  String get protocolCoverageHint;

  /// No description provided for @protocolCoverageRemove.
  ///
  /// In zh, this message translates to:
  /// **'移除覆盖规则'**
  String get protocolCoverageRemove;

  /// No description provided for @protocolSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'协议设置'**
  String get protocolSettingsTitle;

  /// No description provided for @protocolFrameTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'帧类型'**
  String get protocolFrameTypeLabel;

  /// No description provided for @protocolFrameTypeFixed.
  ///
  /// In zh, this message translates to:
  /// **'固定长度'**
  String get protocolFrameTypeFixed;

  /// No description provided for @protocolFrameTypeLength.
  ///
  /// In zh, this message translates to:
  /// **'长度字段'**
  String get protocolFrameTypeLength;

  /// No description provided for @protocolFrameTypeTail.
  ///
  /// In zh, this message translates to:
  /// **'帧尾定界'**
  String get protocolFrameTypeTail;

  /// No description provided for @protocolFrameTypeCoverage.
  ///
  /// In zh, this message translates to:
  /// **'按长度覆盖范围确定帧长'**
  String get protocolFrameTypeCoverage;

  /// No description provided for @protocolLengthFieldLabel.
  ///
  /// In zh, this message translates to:
  /// **'长度字段'**
  String get protocolLengthFieldLabel;

  /// No description provided for @protocolLengthMultiplierLabel.
  ///
  /// In zh, this message translates to:
  /// **'长度乘数'**
  String get protocolLengthMultiplierLabel;

  /// No description provided for @protocolLengthAdjustmentLabel.
  ///
  /// In zh, this message translates to:
  /// **'长度调整'**
  String get protocolLengthAdjustmentLabel;

  /// No description provided for @protocolCoverageConfigHint.
  ///
  /// In zh, this message translates to:
  /// **'选中 length 字段配置各自的覆盖范围；其他字段保持固定长度。'**
  String get protocolCoverageConfigHint;

  /// No description provided for @protocolRemoveCoverageTooltip.
  ///
  /// In zh, this message translates to:
  /// **'移除 {field} 覆盖规则'**
  String protocolRemoveCoverageTooltip(String field);

  /// No description provided for @protocolMaxFrameLengthLabel.
  ///
  /// In zh, this message translates to:
  /// **'最大帧长（字节）'**
  String get protocolMaxFrameLengthLabel;

  /// No description provided for @protocolChecksumRuleLabel.
  ///
  /// In zh, this message translates to:
  /// **'校验规则'**
  String get protocolChecksumRuleLabel;

  /// No description provided for @protocolChecksumNone.
  ///
  /// In zh, this message translates to:
  /// **'无'**
  String get protocolChecksumNone;

  /// No description provided for @protocolStructureEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'从左侧字段库点击添加字段'**
  String get protocolStructureEmptyTitle;

  /// No description provided for @protocolStructureHeader.
  ///
  /// In zh, this message translates to:
  /// **'字段结构（{count}）'**
  String protocolStructureHeader(int count);

  /// No description provided for @protocolAddFieldButton.
  ///
  /// In zh, this message translates to:
  /// **'添加字段'**
  String get protocolAddFieldButton;

  /// No description provided for @protocolDragReorderTooltip.
  ///
  /// In zh, this message translates to:
  /// **'拖拽调整字段顺序'**
  String get protocolDragReorderTooltip;

  /// No description provided for @protocolMoveUpTooltip.
  ///
  /// In zh, this message translates to:
  /// **'上移'**
  String get protocolMoveUpTooltip;

  /// No description provided for @protocolMoveDownTooltip.
  ///
  /// In zh, this message translates to:
  /// **'下移'**
  String get protocolMoveDownTooltip;

  /// No description provided for @toolboxToolBinLink.
  ///
  /// In zh, this message translates to:
  /// **'BIN 拼接'**
  String get toolboxToolBinLink;

  /// No description provided for @toolboxToolCrc.
  ///
  /// In zh, this message translates to:
  /// **'CRC 计算'**
  String get toolboxToolCrc;

  /// No description provided for @toolboxFilePoolTitle.
  ///
  /// In zh, this message translates to:
  /// **'文件列表'**
  String get toolboxFilePoolTitle;

  /// No description provided for @toolboxFilePoolCount.
  ///
  /// In zh, this message translates to:
  /// **'文件列表 ({count})'**
  String toolboxFilePoolCount(int count);

  /// No description provided for @toolboxFilePoolOpenTooltip.
  ///
  /// In zh, this message translates to:
  /// **'打开悬浮文件列表'**
  String get toolboxFilePoolOpenTooltip;

  /// No description provided for @toolboxFilePoolCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'收起悬浮文件列表'**
  String get toolboxFilePoolCloseTooltip;

  /// No description provided for @toolboxFilePoolCollapseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'收起文件列表'**
  String get toolboxFilePoolCollapseTooltip;

  /// No description provided for @toolboxFilePoolAddTooltip.
  ///
  /// In zh, this message translates to:
  /// **'添加文件到列表'**
  String get toolboxFilePoolAddTooltip;

  /// No description provided for @toolboxFilePoolClearTooltip.
  ///
  /// In zh, this message translates to:
  /// **'清空文件列表'**
  String get toolboxFilePoolClearTooltip;

  /// No description provided for @toolboxFilePoolHint.
  ///
  /// In zh, this message translates to:
  /// **'双击载入当前页：{tool}'**
  String toolboxFilePoolHint(String tool);

  /// No description provided for @toolboxFilePoolFilterPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'筛选文件名或路径…'**
  String get toolboxFilePoolFilterPlaceholder;

  /// No description provided for @toolboxFilePoolEmpty.
  ///
  /// In zh, this message translates to:
  /// **'拖入任意文件到此页，或点击右上角 + 添加'**
  String get toolboxFilePoolEmpty;

  /// No description provided for @toolboxFilePoolNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'无匹配文件'**
  String get toolboxFilePoolNoMatch;

  /// No description provided for @toolboxFilePoolDropBanner.
  ///
  /// In zh, this message translates to:
  /// **'松开以收入文件列表并载入「{tool}」'**
  String toolboxFilePoolDropBanner(String tool);

  /// No description provided for @toolboxFilePoolIsolationHint.
  ///
  /// In zh, this message translates to:
  /// **'各工具工作区彼此隔离，可在右侧文件列表中双击复用'**
  String get toolboxFilePoolIsolationHint;

  /// No description provided for @toolboxFilePoolPartialUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'已收入右侧文件列表；另有 {count} 个文件不适用于「{tool}」'**
  String toolboxFilePoolPartialUnsupported(int count, String tool);

  /// No description provided for @toolboxFilePoolAllUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'已收入右侧文件列表；「{tool}」不支持所拖入的文件格式'**
  String toolboxFilePoolAllUnsupported(String tool);

  /// No description provided for @toolboxFileEntryUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'「{name}」不适用于「{tool}」'**
  String toolboxFileEntryUnsupported(String name, String tool);

  /// No description provided for @toolboxFileEntryLoadTooltip.
  ///
  /// In zh, this message translates to:
  /// **'{path}\n双击载入「{tool}」'**
  String toolboxFileEntryLoadTooltip(String path, String tool);

  /// No description provided for @toolboxFileEntryUnsupportedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'{path}\n当前页「{tool}」不支持此扩展名'**
  String toolboxFileEntryUnsupportedTooltip(String path, String tool);

  /// No description provided for @toolboxFileEntryNotApplicable.
  ///
  /// In zh, this message translates to:
  /// **'{size} · 不适用'**
  String toolboxFileEntryNotApplicable(String size);

  /// No description provided for @toolboxFileEntryLoadAction.
  ///
  /// In zh, this message translates to:
  /// **'载入到「{tool}」'**
  String toolboxFileEntryLoadAction(String tool);

  /// No description provided for @toolboxFileEntryRemoveTooltip.
  ///
  /// In zh, this message translates to:
  /// **'从列表移除'**
  String get toolboxFileEntryRemoveTooltip;

  /// No description provided for @toolboxTabCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭标签'**
  String get toolboxTabCloseTooltip;

  /// No description provided for @toolboxErrorCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭错误提示'**
  String get toolboxErrorCloseTooltip;

  /// No description provided for @toolboxDropChooseFile.
  ///
  /// In zh, this message translates to:
  /// **'选择文件'**
  String get toolboxDropChooseFile;

  /// No description provided for @toolboxDropSupportedFiles.
  ///
  /// In zh, this message translates to:
  /// **'支持的文件'**
  String get toolboxDropSupportedFiles;

  /// No description provided for @toolboxDropIgnoredUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'包含不支持的文件类型，已忽略'**
  String get toolboxDropIgnoredUnsupported;

  /// No description provided for @toolboxHexViewerEmpty.
  ///
  /// In zh, this message translates to:
  /// **'拖入或导入文件后显示 HEX/ASCII 数据'**
  String get toolboxHexViewerEmpty;

  /// No description provided for @binLinkStatusOverlap.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个段 | {used} | 检测到重叠'**
  String binLinkStatusOverlap(int count, String used);

  /// No description provided for @binLinkStatusNormal.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个段 | {used}'**
  String binLinkStatusNormal(int count, String used);

  /// No description provided for @binLinkStatusPaddingSuffix.
  ///
  /// In zh, this message translates to:
  /// **' | 填充 {padding}'**
  String binLinkStatusPaddingSuffix(String padding);

  /// No description provided for @binLinkStatusReady.
  ///
  /// In zh, this message translates to:
  /// **'就绪 — 拖入或打开 BIN 文件'**
  String get binLinkStatusReady;

  /// No description provided for @binLinkCustomFillTitle.
  ///
  /// In zh, this message translates to:
  /// **'自定义填充值'**
  String get binLinkCustomFillTitle;

  /// No description provided for @binLinkCustomFillPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入单字节 HEX 值，如 FF'**
  String get binLinkCustomFillPlaceholder;

  /// No description provided for @binLinkFileFilter.
  ///
  /// In zh, this message translates to:
  /// **'BIN 文件'**
  String get binLinkFileFilter;

  /// No description provided for @binLinkOverwriteTag.
  ///
  /// In zh, this message translates to:
  /// **'{name} [覆盖]'**
  String binLinkOverwriteTag(String name);

  /// No description provided for @binLinkPaddingLabel.
  ///
  /// In zh, this message translates to:
  /// **'填充 {amount}'**
  String binLinkPaddingLabel(String amount);

  /// No description provided for @binLinkPaddingHexLabel.
  ///
  /// In zh, this message translates to:
  /// **'填充 {count} B ({hex})'**
  String binLinkPaddingHexLabel(int count, String hex);

  /// No description provided for @binLinkMinimapJump.
  ///
  /// In zh, this message translates to:
  /// **'跳转至 {label}'**
  String binLinkMinimapJump(String label);

  /// No description provided for @binLinkDropHint.
  ///
  /// In zh, this message translates to:
  /// **'拖放 BIN 文件到此处导入'**
  String get binLinkDropHint;

  /// No description provided for @binLinkImportBin.
  ///
  /// In zh, this message translates to:
  /// **'导入 BIN'**
  String get binLinkImportBin;

  /// No description provided for @binLinkAddSegment.
  ///
  /// In zh, this message translates to:
  /// **'新增数据段'**
  String get binLinkAddSegment;

  /// No description provided for @binLinkAutoArrange.
  ///
  /// In zh, this message translates to:
  /// **'自动排列'**
  String get binLinkAutoArrange;

  /// No description provided for @binLinkCheckConflict.
  ///
  /// In zh, this message translates to:
  /// **'检查冲突'**
  String get binLinkCheckConflict;

  /// No description provided for @binLinkExportBin.
  ///
  /// In zh, this message translates to:
  /// **'导出 BIN'**
  String get binLinkExportBin;

  /// No description provided for @binLinkFillPrefix.
  ///
  /// In zh, this message translates to:
  /// **'填充：'**
  String get binLinkFillPrefix;

  /// No description provided for @binLinkActionsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'操作'**
  String get binLinkActionsTooltip;

  /// No description provided for @binLinkCustomFillOption.
  ///
  /// In zh, this message translates to:
  /// **'自定义…'**
  String get binLinkCustomFillOption;

  /// No description provided for @binLinkStateError.
  ///
  /// In zh, this message translates to:
  /// **'错误'**
  String get binLinkStateError;

  /// No description provided for @binLinkStateReady.
  ///
  /// In zh, this message translates to:
  /// **'就绪'**
  String get binLinkStateReady;

  /// No description provided for @binLinkStatusSegments.
  ///
  /// In zh, this message translates to:
  /// **'分段：{enabled}/{total}'**
  String binLinkStatusSegments(int enabled, int total);

  /// No description provided for @binLinkStatusUsed.
  ///
  /// In zh, this message translates to:
  /// **'已用：{used}'**
  String binLinkStatusUsed(String used);

  /// No description provided for @binLinkStatusPadding.
  ///
  /// In zh, this message translates to:
  /// **'填充：{padding}'**
  String binLinkStatusPadding(String padding);

  /// No description provided for @binLinkConflictDetected.
  ///
  /// In zh, this message translates to:
  /// **'检测到重叠'**
  String get binLinkConflictDetected;

  /// No description provided for @binLinkNoConflict.
  ///
  /// In zh, this message translates to:
  /// **'无冲突'**
  String get binLinkNoConflict;

  /// No description provided for @binLinkNoEnabledSegments.
  ///
  /// In zh, this message translates to:
  /// **'暂无启用的分段'**
  String get binLinkNoEnabledSegments;

  /// No description provided for @binLinkEmptyListTitle.
  ///
  /// In zh, this message translates to:
  /// **'尚未添加片段'**
  String get binLinkEmptyListTitle;

  /// No description provided for @binLinkEmptyListDesc.
  ///
  /// In zh, this message translates to:
  /// **'点击顶部「导入 BIN」或拖入文件'**
  String get binLinkEmptyListDesc;

  /// No description provided for @binLinkAlignNone.
  ///
  /// In zh, this message translates to:
  /// **'无'**
  String get binLinkAlignNone;

  /// No description provided for @binLinkTagSize.
  ///
  /// In zh, this message translates to:
  /// **'大小'**
  String get binLinkTagSize;

  /// No description provided for @binLinkTagFill.
  ///
  /// In zh, this message translates to:
  /// **'填充'**
  String get binLinkTagFill;

  /// No description provided for @binLinkOverlapWith.
  ///
  /// In zh, this message translates to:
  /// **'与 {name} 重叠'**
  String binLinkOverlapWith(String name);

  /// No description provided for @binLinkHexInputPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入 HEX 数据，如：48 65 6C 6C 6F'**
  String get binLinkHexInputPlaceholder;

  /// No description provided for @binLinkToggleDisable.
  ///
  /// In zh, this message translates to:
  /// **'点击禁用'**
  String get binLinkToggleDisable;

  /// No description provided for @binLinkToggleEnable.
  ///
  /// In zh, this message translates to:
  /// **'点击启用'**
  String get binLinkToggleEnable;

  /// No description provided for @binLinkAddressLabel.
  ///
  /// In zh, this message translates to:
  /// **'地址'**
  String get binLinkAddressLabel;

  /// No description provided for @binLinkAddressLockedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'已锁定地址（点击解锁）'**
  String get binLinkAddressLockedTooltip;

  /// No description provided for @binLinkAddressUnlockTooltip.
  ///
  /// In zh, this message translates to:
  /// **'锁定地址（自动排列/拖拽排序时保持不变）'**
  String get binLinkAddressUnlockTooltip;

  /// No description provided for @binLinkAlignLabel.
  ///
  /// In zh, this message translates to:
  /// **'对齐'**
  String get binLinkAlignLabel;

  /// No description provided for @binLinkAlignDisabledPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'不对齐'**
  String get binLinkAlignDisabledPlaceholder;

  /// No description provided for @binLinkAlignPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'无 / 4K'**
  String get binLinkAlignPlaceholder;

  /// No description provided for @binLinkAlignOverwriteTooltip.
  ///
  /// In zh, this message translates to:
  /// **'覆盖模式不参与对齐填充'**
  String get binLinkAlignOverwriteTooltip;

  /// No description provided for @binLinkAlignSelectTooltip.
  ///
  /// In zh, this message translates to:
  /// **'选择对齐挡位（亦支持直接输入，如 4K / 0x1000）'**
  String get binLinkAlignSelectTooltip;

  /// No description provided for @binLinkDeleteSegmentTooltip.
  ///
  /// In zh, this message translates to:
  /// **'删除片段'**
  String get binLinkDeleteSegmentTooltip;

  /// No description provided for @binLinkModeOverwriteTooltip.
  ///
  /// In zh, this message translates to:
  /// **'当前：覆盖模式（允许与已有片段重合，点击切换为插入）'**
  String get binLinkModeOverwriteTooltip;

  /// No description provided for @binLinkModeInsertTooltip.
  ///
  /// In zh, this message translates to:
  /// **'当前：插入模式（独立占用地址，点击切换为覆盖）'**
  String get binLinkModeInsertTooltip;

  /// No description provided for @binLinkModeOverwrite.
  ///
  /// In zh, this message translates to:
  /// **'覆盖'**
  String get binLinkModeOverwrite;

  /// No description provided for @binLinkModeInsert.
  ///
  /// In zh, this message translates to:
  /// **'插入'**
  String get binLinkModeInsert;

  /// No description provided for @crcStatusReady.
  ///
  /// In zh, this message translates to:
  /// **'就绪 — 拖入或打开文件'**
  String get crcStatusReady;

  /// No description provided for @crcStatusNoSelection.
  ///
  /// In zh, this message translates to:
  /// **'未选中文件'**
  String get crcStatusNoSelection;

  /// No description provided for @crcFilePreview.
  ///
  /// In zh, this message translates to:
  /// **'文件预览：{selected} / {total} 个文件 · {size}'**
  String crcFilePreview(int selected, int total, String size);

  /// No description provided for @crcDataInputTitle.
  ///
  /// In zh, this message translates to:
  /// **'数据输入'**
  String get crcDataInputTitle;

  /// No description provided for @crcInputModeFile.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get crcInputModeFile;

  /// No description provided for @crcHexPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：31 32 33 34'**
  String get crcHexPlaceholder;

  /// No description provided for @crcAsciiPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：hello world'**
  String get crcAsciiPlaceholder;

  /// No description provided for @crcImportFilesTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入文件'**
  String get crcImportFilesTitle;

  /// No description provided for @crcImportFilesSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'拖入或点击选择文件，计算 CRC（支持多选）'**
  String get crcImportFilesSubtitle;

  /// No description provided for @crcParamsTitle.
  ///
  /// In zh, this message translates to:
  /// **'CRC 参数'**
  String get crcParamsTitle;

  /// No description provided for @crcPresetModel.
  ///
  /// In zh, this message translates to:
  /// **'预设模型'**
  String get crcPresetModel;

  /// No description provided for @crcCustomModel.
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get crcCustomModel;

  /// No description provided for @crcParamWidth.
  ///
  /// In zh, this message translates to:
  /// **'宽度 WIDTH'**
  String get crcParamWidth;

  /// No description provided for @crcParamPoly.
  ///
  /// In zh, this message translates to:
  /// **'多项式 POLY (HEX)'**
  String get crcParamPoly;

  /// No description provided for @crcParamInit.
  ///
  /// In zh, this message translates to:
  /// **'初始值 INIT (HEX)'**
  String get crcParamInit;

  /// No description provided for @crcParamXorOut.
  ///
  /// In zh, this message translates to:
  /// **'结果异或值 XOROUT (HEX)'**
  String get crcParamXorOut;

  /// No description provided for @crcParamRefIn.
  ///
  /// In zh, this message translates to:
  /// **'输入数据反转 REFIN'**
  String get crcParamRefIn;

  /// No description provided for @crcParamRefOut.
  ///
  /// In zh, this message translates to:
  /// **'输出数据反转 REFOUT'**
  String get crcParamRefOut;

  /// No description provided for @crcPresetListTooltip.
  ///
  /// In zh, this message translates to:
  /// **'查看 CRC 参数模型列表'**
  String get crcPresetListTooltip;

  /// No description provided for @crcPresetListTitle.
  ///
  /// In zh, this message translates to:
  /// **'CRC 参数模型列表'**
  String get crcPresetListTitle;

  /// No description provided for @crcDocTitle.
  ///
  /// In zh, this message translates to:
  /// **'CRC 参数说明'**
  String get crcDocTitle;

  /// No description provided for @crcDocIntro.
  ///
  /// In zh, this message translates to:
  /// **'CRC（循环冗余校验，Cyclic Redundancy Check）是数据通信中最常用的检错校验算法，支持任意长度的数据域与校验位宽。发送端对数据执行多项式除法并将余数附加到帧尾，接收端按相同参数复算比对，以验证传输完整性。'**
  String get crcDocIntro;

  /// No description provided for @crcDocModelHeading.
  ///
  /// In zh, this message translates to:
  /// **'参数模型定义：'**
  String get crcDocModelHeading;

  /// No description provided for @crcDocName.
  ///
  /// In zh, this message translates to:
  /// **'NAME：参数模型名称。'**
  String get crcDocName;

  /// No description provided for @crcDocWidth.
  ///
  /// In zh, this message translates to:
  /// **'WIDTH：校验位宽（CRC 比特数）。'**
  String get crcDocWidth;

  /// No description provided for @crcDocPoly.
  ///
  /// In zh, this message translates to:
  /// **'POLY：生成多项式简写（HEX 表示）。例如 CRC-32 为 0x04C11DB7，省略最高位“1”，完整生成多项式为 0x104C11DB7。'**
  String get crcDocPoly;

  /// No description provided for @crcDocInit.
  ///
  /// In zh, this message translates to:
  /// **'INIT：算法开始时 CRC 寄存器的初始值（HEX 表示）。'**
  String get crcDocInit;

  /// No description provided for @crcDocRefIn.
  ///
  /// In zh, this message translates to:
  /// **'REFIN：输入数据的每个字节是否按位反转（True / False）。'**
  String get crcDocRefIn;

  /// No description provided for @crcDocRefOut.
  ///
  /// In zh, this message translates to:
  /// **'REFOUT：计算完成后、异或输出前，结果是否按位反转（True / False）。'**
  String get crcDocRefOut;

  /// No description provided for @crcDocXorOut.
  ///
  /// In zh, this message translates to:
  /// **'XOROUT：计算结果与此值异或后得到最终 CRC 值。'**
  String get crcDocXorOut;

  /// No description provided for @crcTableColName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get crcTableColName;

  /// No description provided for @crcTableColWidth.
  ///
  /// In zh, this message translates to:
  /// **'宽度'**
  String get crcTableColWidth;

  /// No description provided for @crcTableColPoly.
  ///
  /// In zh, this message translates to:
  /// **'多项式 (POLY)'**
  String get crcTableColPoly;

  /// No description provided for @crcTableColInit.
  ///
  /// In zh, this message translates to:
  /// **'初始值 (INIT)'**
  String get crcTableColInit;

  /// No description provided for @crcTableColXorOut.
  ///
  /// In zh, this message translates to:
  /// **'异或值 (XOROUT)'**
  String get crcTableColXorOut;

  /// No description provided for @crcTableColRefIn.
  ///
  /// In zh, this message translates to:
  /// **'输入反转'**
  String get crcTableColRefIn;

  /// No description provided for @crcTableColRefOut.
  ///
  /// In zh, this message translates to:
  /// **'输出反转'**
  String get crcTableColRefOut;

  /// No description provided for @crcPolyPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：8005'**
  String get crcPolyPlaceholder;

  /// No description provided for @crcInitPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：FFFF'**
  String get crcInitPlaceholder;

  /// No description provided for @crcXorOutPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：0000'**
  String get crcXorOutPlaceholder;

  /// No description provided for @crcResultTitle.
  ///
  /// In zh, this message translates to:
  /// **'计算结果'**
  String get crcResultTitle;

  /// No description provided for @crcCalculating.
  ///
  /// In zh, this message translates to:
  /// **'正在计算 CRC…'**
  String get crcCalculating;

  /// No description provided for @crcInputPrompt.
  ///
  /// In zh, this message translates to:
  /// **'请输入数据'**
  String get crcInputPrompt;

  /// No description provided for @crcCannotCalculate.
  ///
  /// In zh, this message translates to:
  /// **'无法计算（请检查输入）'**
  String get crcCannotCalculate;

  /// No description provided for @crcByteLength.
  ///
  /// In zh, this message translates to:
  /// **'字节长度：{count} 字节'**
  String crcByteLength(int count);

  /// No description provided for @crcRemoveFileTooltip.
  ///
  /// In zh, this message translates to:
  /// **'移除'**
  String get crcRemoveFileTooltip;

  /// No description provided for @hxeStatusFiles.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个文件 · {name} · {size}{unsaved}'**
  String hxeStatusFiles(int count, String name, String size, String unsaved);

  /// No description provided for @hxeStatusUnsavedSuffix.
  ///
  /// In zh, this message translates to:
  /// **' · 未保存'**
  String get hxeStatusUnsavedSuffix;

  /// No description provided for @hxeStatusReady.
  ///
  /// In zh, this message translates to:
  /// **'就绪 — 拖入 HEX/BIN 文件或在右侧文件列表中双击载入'**
  String get hxeStatusReady;

  /// No description provided for @hxeCopiedOffset.
  ///
  /// In zh, this message translates to:
  /// **'已复制当前位置：0x{offset}'**
  String hxeCopiedOffset(String offset);

  /// No description provided for @hxeClipboardEmpty.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板为空，无法粘贴'**
  String get hxeClipboardEmpty;

  /// No description provided for @hxeNoFiles.
  ///
  /// In zh, this message translates to:
  /// **'请先导入 HEX/BIN 文件'**
  String get hxeNoFiles;

  /// No description provided for @hxeExportBusy.
  ///
  /// In zh, this message translates to:
  /// **'正在导出文件，请稍后再试'**
  String get hxeExportBusy;

  /// No description provided for @hxeChooseFolder.
  ///
  /// In zh, this message translates to:
  /// **'选择批量导出目录'**
  String get hxeChooseFolder;

  /// No description provided for @hxeExistingFiles.
  ///
  /// In zh, this message translates to:
  /// **'以下文件已存在'**
  String get hxeExistingFiles;

  /// No description provided for @hxeOverwriteAll.
  ///
  /// In zh, this message translates to:
  /// **'全部覆盖'**
  String get hxeOverwriteAll;

  /// No description provided for @hxeSkipExisting.
  ///
  /// In zh, this message translates to:
  /// **'跳过已有文件'**
  String get hxeSkipExisting;

  /// No description provided for @hxeExportReport.
  ///
  /// In zh, this message translates to:
  /// **'导出结果'**
  String get hxeExportReport;

  /// No description provided for @hxeExportCounts.
  ///
  /// In zh, this message translates to:
  /// **'成功 {saved} 份，失败 {failed} 份，跳过 {skipped} 份'**
  String hxeExportCounts(int saved, int failed, int skipped);

  /// No description provided for @hxePreflightFailed.
  ///
  /// In zh, this message translates to:
  /// **'导出预检未通过，未写入任何文件'**
  String get hxePreflightFailed;

  /// No description provided for @hxeTargetCollision.
  ///
  /// In zh, this message translates to:
  /// **'多份文档指向同一个目标文件'**
  String get hxeTargetCollision;

  /// No description provided for @hxeDestinationChanged.
  ///
  /// In zh, this message translates to:
  /// **'确认后目标文件已变化，未覆盖'**
  String get hxeDestinationChanged;

  /// No description provided for @hxeUnifiedAddress.
  ///
  /// In zh, this message translates to:
  /// **'统一指定起始地址'**
  String get hxeUnifiedAddress;

  /// No description provided for @hxeOriginalBases.
  ///
  /// In zh, this message translates to:
  /// **'默认沿用各文件原始基址，BIN 文件从 0 开始。'**
  String get hxeOriginalBases;

  /// No description provided for @hxeInvalidAddress.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的起始地址，导出范围不得超过 0xFFFFFFFF。'**
  String get hxeInvalidAddress;

  /// No description provided for @hxeExportHexTitle.
  ///
  /// In zh, this message translates to:
  /// **'导出 HEX - 起始地址'**
  String get hxeExportHexTitle;

  /// No description provided for @hxeBatchExportHexTitle.
  ///
  /// In zh, this message translates to:
  /// **'批量导出 HEX - 起始地址'**
  String get hxeBatchExportHexTitle;

  /// No description provided for @hxeExportHexDesc.
  ///
  /// In zh, this message translates to:
  /// **'设置 HEX 文件的起始地址（偏移量）'**
  String get hxeExportHexDesc;

  /// No description provided for @hxeSkipAddressHoles.
  ///
  /// In zh, this message translates to:
  /// **'跳过地址空洞'**
  String get hxeSkipAddressHoles;

  /// No description provided for @hxeAddressHoleLegend.
  ///
  /// In zh, this message translates to:
  /// **'地址空洞'**
  String get hxeAddressHoleLegend;

  /// No description provided for @hxeAddressHoleTooltip.
  ///
  /// In zh, this message translates to:
  /// **'空洞中的 FF 仅用于占位。文件原有的 FF 属于有效数据，和其他字节显示一致。'**
  String get hxeAddressHoleTooltip;

  /// No description provided for @hxeSkipAddressHolesHint.
  ///
  /// In zh, this message translates to:
  /// **'默认用 FF 填满地址空洞。勾选后跳过所有空洞（含首尾），保留全部有效数据，包括原有的 FF。'**
  String get hxeSkipAddressHolesHint;

  /// No description provided for @hxeNoAddressHolesHint.
  ///
  /// In zh, this message translates to:
  /// **'当前文件没有地址空洞。所有字节（包括 FF）都是有效数据，导出时会保留。'**
  String get hxeNoAddressHolesHint;

  /// No description provided for @hxeBinNoAddressHolesHint.
  ///
  /// In zh, this message translates to:
  /// **'BIN 文件的地址连续，没有可跳过的空洞。导出时会保留所有字节，包括 FF。'**
  String get hxeBinNoAddressHolesHint;

  /// No description provided for @hxeBatchNoAddressHolesHint.
  ///
  /// In zh, this message translates to:
  /// **'本次导出的文件都没有地址空洞。导出时会保留所有字节，包括 FF。'**
  String get hxeBatchNoAddressHolesHint;

  /// No description provided for @hxeStartAddressLabel.
  ///
  /// In zh, this message translates to:
  /// **'起始地址'**
  String get hxeStartAddressLabel;

  /// No description provided for @hxeStartAddressPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'支持十六进制 (0x…) 或十进制'**
  String get hxeStartAddressPlaceholder;

  /// No description provided for @hxeTabTooltip.
  ///
  /// In zh, this message translates to:
  /// **'{path}\n{size}{unsaved}'**
  String hxeTabTooltip(String path, String size, String unsaved);

  /// No description provided for @hxeUnsavedChangesSuffix.
  ///
  /// In zh, this message translates to:
  /// **' · 未保存修改'**
  String get hxeUnsavedChangesSuffix;

  /// No description provided for @binMenuUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get binMenuUndo;

  /// No description provided for @binMenuCut.
  ///
  /// In zh, this message translates to:
  /// **'剪切'**
  String get binMenuCut;

  /// No description provided for @binMenuCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get binMenuCopy;

  /// No description provided for @binMenuPasteInsert.
  ///
  /// In zh, this message translates to:
  /// **'插入式粘贴'**
  String get binMenuPasteInsert;

  /// No description provided for @binMenuPasteOverwrite.
  ///
  /// In zh, this message translates to:
  /// **'覆盖式粘贴'**
  String get binMenuPasteOverwrite;

  /// No description provided for @binMenuDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get binMenuDelete;

  /// No description provided for @binMenuFillSelection.
  ///
  /// In zh, this message translates to:
  /// **'填充选区…'**
  String get binMenuFillSelection;

  /// No description provided for @binMenuSelectRange.
  ///
  /// In zh, this message translates to:
  /// **'选择范围…'**
  String get binMenuSelectRange;

  /// No description provided for @binMenuSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get binMenuSelectAll;

  /// No description provided for @binMenuCopyOffset.
  ///
  /// In zh, this message translates to:
  /// **'复制当前位置'**
  String get binMenuCopyOffset;

  /// No description provided for @binMenuExportBin.
  ///
  /// In zh, this message translates to:
  /// **'导出 BIN'**
  String get binMenuExportBin;

  /// No description provided for @binMenuExportHex.
  ///
  /// In zh, this message translates to:
  /// **'导出 HEX…'**
  String get binMenuExportHex;

  /// No description provided for @binMenuBatchExportBin.
  ///
  /// In zh, this message translates to:
  /// **'批量导出 BIN'**
  String get binMenuBatchExportBin;

  /// No description provided for @binMenuBatchExportHex.
  ///
  /// In zh, this message translates to:
  /// **'批量导出 HEX…'**
  String get binMenuBatchExportHex;

  /// No description provided for @binFillErrRandomRange.
  ///
  /// In zh, this message translates to:
  /// **'第 {pass} 次随机字节范围必须为整数（0 - 255）'**
  String binFillErrRandomRange(int pass);

  /// No description provided for @binFillDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'填充选区（{bytes} B）'**
  String binFillDialogTitle(int bytes);

  /// No description provided for @binFillPassesTitle.
  ///
  /// In zh, this message translates to:
  /// **'次数'**
  String get binFillPassesTitle;

  /// No description provided for @binFillPassLabel.
  ///
  /// In zh, this message translates to:
  /// **'第 {index} 次'**
  String binFillPassLabel(int index);

  /// No description provided for @binFillAdd.
  ///
  /// In zh, this message translates to:
  /// **'添加'**
  String get binFillAdd;

  /// No description provided for @binFillOverwriteContent.
  ///
  /// In zh, this message translates to:
  /// **'覆写内容'**
  String get binFillOverwriteContent;

  /// No description provided for @binFillHexLabel.
  ///
  /// In zh, this message translates to:
  /// **'HEX 值：'**
  String get binFillHexLabel;

  /// No description provided for @binFillHexPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'如 00 或 DE AD'**
  String get binFillHexPlaceholder;

  /// No description provided for @binFillRandomLabel.
  ///
  /// In zh, this message translates to:
  /// **'随机字节：'**
  String get binFillRandomLabel;

  /// No description provided for @binFillRangeDecimal.
  ///
  /// In zh, this message translates to:
  /// **'范围（十进制）：'**
  String get binFillRangeDecimal;

  /// No description provided for @binFillPresetsTitle.
  ///
  /// In zh, this message translates to:
  /// **'预置覆写方法'**
  String get binFillPresetsTitle;

  /// No description provided for @binFillPresetZero.
  ///
  /// In zh, this message translates to:
  /// **'写入零字节'**
  String get binFillPresetZero;

  /// No description provided for @binFillPresetDod.
  ///
  /// In zh, this message translates to:
  /// **'国防部标准 (DoD)'**
  String get binFillPresetDod;

  /// No description provided for @binRangeErrEmpty.
  ///
  /// In zh, this message translates to:
  /// **'当前数据为空，无法选择范围'**
  String get binRangeErrEmpty;

  /// No description provided for @binRangeErrStartInvalid.
  ///
  /// In zh, this message translates to:
  /// **'起始位置格式无效'**
  String get binRangeErrStartInvalid;

  /// No description provided for @binRangeErrEndBeforeStart.
  ///
  /// In zh, this message translates to:
  /// **'终止位置必须大于等于起始位置'**
  String get binRangeErrEndBeforeStart;

  /// No description provided for @binRangeErrLengthPositive.
  ///
  /// In zh, this message translates to:
  /// **'长度必须大于 0'**
  String get binRangeErrLengthPositive;

  /// No description provided for @binRangeErrOutOfBounds.
  ///
  /// In zh, this message translates to:
  /// **'范围超出数据边界（有效偏移 0 - {maxOffset}）'**
  String binRangeErrOutOfBounds(String maxOffset);

  /// No description provided for @binRangeDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择范围'**
  String get binRangeDialogTitle;

  /// No description provided for @binRangeStartLabel.
  ///
  /// In zh, this message translates to:
  /// **'起始位置：'**
  String get binRangeStartLabel;

  /// No description provided for @binRangeEndLabel.
  ///
  /// In zh, this message translates to:
  /// **'终止位置：'**
  String get binRangeEndLabel;

  /// No description provided for @binRangeLengthLabel.
  ///
  /// In zh, this message translates to:
  /// **'长度：'**
  String get binRangeLengthLabel;

  /// No description provided for @binRangeRadixHex.
  ///
  /// In zh, this message translates to:
  /// **'十六进制'**
  String get binRangeRadixHex;

  /// No description provided for @binRangeRadixDec.
  ///
  /// In zh, this message translates to:
  /// **'十进制'**
  String get binRangeRadixDec;

  /// No description provided for @binRangeRadixOct.
  ///
  /// In zh, this message translates to:
  /// **'八进制'**
  String get binRangeRadixOct;

  /// No description provided for @ch34xDropHint.
  ///
  /// In zh, this message translates to:
  /// **'松开以加载寄存器映射'**
  String get ch34xDropHint;

  /// No description provided for @ch34xDropFormatHint.
  ///
  /// In zh, this message translates to:
  /// **'支持 .xlsx 格式'**
  String get ch34xDropFormatHint;

  /// No description provided for @ch34xDriverNotLoaded.
  ///
  /// In zh, this message translates to:
  /// **'CH341 驱动未加载'**
  String get ch34xDriverNotLoaded;

  /// No description provided for @ch34xConnectedDevice.
  ///
  /// In zh, this message translates to:
  /// **'已连接 {device}'**
  String ch34xConnectedDevice(String device);

  /// No description provided for @ch34xReadyWithDevices.
  ///
  /// In zh, this message translates to:
  /// **'就绪 — {count} 个设备可用'**
  String ch34xReadyWithDevices(int count);

  /// No description provided for @ch34xReadyNoDevice.
  ///
  /// In zh, this message translates to:
  /// **'就绪 — 未检测到设备'**
  String get ch34xReadyNoDevice;

  /// No description provided for @ch34xTabRegister.
  ///
  /// In zh, this message translates to:
  /// **'寄存器'**
  String get ch34xTabRegister;

  /// No description provided for @ch34xTabNewRegister.
  ///
  /// In zh, this message translates to:
  /// **'新建寄存器'**
  String get ch34xTabNewRegister;

  /// No description provided for @ch34xTabTransform.
  ///
  /// In zh, this message translates to:
  /// **'总线读写'**
  String get ch34xTabTransform;

  /// No description provided for @ch34xInfoInterface.
  ///
  /// In zh, this message translates to:
  /// **'接口'**
  String get ch34xInfoInterface;

  /// No description provided for @ch34xInfoDeviceAddr.
  ///
  /// In zh, this message translates to:
  /// **'设备地址'**
  String get ch34xInfoDeviceAddr;

  /// No description provided for @ch34xInfoSpeed.
  ///
  /// In zh, this message translates to:
  /// **'速率'**
  String get ch34xInfoSpeed;

  /// No description provided for @ch34xInfoBaseAddr.
  ///
  /// In zh, this message translates to:
  /// **'基地址'**
  String get ch34xInfoBaseAddr;

  /// No description provided for @ch34xInfoByteOrder.
  ///
  /// In zh, this message translates to:
  /// **'字节序'**
  String get ch34xInfoByteOrder;

  /// No description provided for @ch34xInfoRegCount.
  ///
  /// In zh, this message translates to:
  /// **'寄存器数'**
  String get ch34xInfoRegCount;

  /// No description provided for @ch34xRegCountValue.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个'**
  String ch34xRegCountValue(int count);

  /// No description provided for @ch34xNoDeviceDetected.
  ///
  /// In zh, this message translates to:
  /// **'未检测到 CH341 设备'**
  String get ch34xNoDeviceDetected;

  /// No description provided for @ch34xRefreshDevicesTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新设备列表'**
  String get ch34xRefreshDevicesTooltip;

  /// No description provided for @ch34xI2cSpeedPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'I2C 速率'**
  String get ch34xI2cSpeedPlaceholder;

  /// No description provided for @ch34xDisconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开'**
  String get ch34xDisconnect;

  /// No description provided for @ch34xConnecting.
  ///
  /// In zh, this message translates to:
  /// **'连接中…'**
  String get ch34xConnecting;

  /// No description provided for @ch34xConnect.
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get ch34xConnect;

  /// No description provided for @ch34xOpLogTitle.
  ///
  /// In zh, this message translates to:
  /// **'操作日志'**
  String get ch34xOpLogTitle;

  /// No description provided for @ch34xClearLogTooltip.
  ///
  /// In zh, this message translates to:
  /// **'清空日志'**
  String get ch34xClearLogTooltip;

  /// No description provided for @ch34xOpLogEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂无操作日志'**
  String get ch34xOpLogEmptyTitle;

  /// No description provided for @ch34xOpLogEmptyDesc.
  ///
  /// In zh, this message translates to:
  /// **'执行读取或写入寄存器后将在此记录'**
  String get ch34xOpLogEmptyDesc;

  /// No description provided for @ch34xExcelFilter.
  ///
  /// In zh, this message translates to:
  /// **'Excel 工作簿'**
  String get ch34xExcelFilter;

  /// No description provided for @ch34xNoRegSelectedTitle.
  ///
  /// In zh, this message translates to:
  /// **'未选择寄存器'**
  String get ch34xNoRegSelectedTitle;

  /// No description provided for @ch34xNoRegSelectedDesc.
  ///
  /// In zh, this message translates to:
  /// **'从列表选择或新建寄存器后编辑位域定义'**
  String get ch34xNoRegSelectedDesc;

  /// No description provided for @ch34xChipConfigTitle.
  ///
  /// In zh, this message translates to:
  /// **'芯片配置'**
  String get ch34xChipConfigTitle;

  /// No description provided for @ch34xExportExcel.
  ///
  /// In zh, this message translates to:
  /// **'导出 Excel'**
  String get ch34xExportExcel;

  /// No description provided for @ch34xFieldModuleName.
  ///
  /// In zh, this message translates to:
  /// **'模块名称'**
  String get ch34xFieldModuleName;

  /// No description provided for @ch34xFieldVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get ch34xFieldVersion;

  /// No description provided for @ch34xFieldInterfaceType.
  ///
  /// In zh, this message translates to:
  /// **'接口类型'**
  String get ch34xFieldInterfaceType;

  /// No description provided for @ch34xFieldSpeedKhz.
  ///
  /// In zh, this message translates to:
  /// **'速率 (kHz)'**
  String get ch34xFieldSpeedKhz;

  /// No description provided for @ch34xDeselectAll.
  ///
  /// In zh, this message translates to:
  /// **'取消全选'**
  String get ch34xDeselectAll;

  /// No description provided for @ch34xAddRegister.
  ///
  /// In zh, this message translates to:
  /// **'添加寄存器'**
  String get ch34xAddRegister;

  /// No description provided for @ch34xDeleteCount.
  ///
  /// In zh, this message translates to:
  /// **'删除 ({count})'**
  String ch34xDeleteCount(int count);

  /// No description provided for @ch34xBitWidthLabel.
  ///
  /// In zh, this message translates to:
  /// **'位宽'**
  String get ch34xBitWidthLabel;

  /// No description provided for @ch34xRegEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'寄存器编辑'**
  String get ch34xRegEditTitle;

  /// No description provided for @ch34xDeleteRegisterTooltip.
  ///
  /// In zh, this message translates to:
  /// **'删除寄存器'**
  String get ch34xDeleteRegisterTooltip;

  /// No description provided for @ch34xFieldRegName.
  ///
  /// In zh, this message translates to:
  /// **'寄存器名称'**
  String get ch34xFieldRegName;

  /// No description provided for @ch34xFieldOffsetHex.
  ///
  /// In zh, this message translates to:
  /// **'偏移 (HEX)'**
  String get ch34xFieldOffsetHex;

  /// No description provided for @ch34xBitFieldSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'位域定义'**
  String get ch34xBitFieldSectionTitle;

  /// No description provided for @ch34xAddBitField.
  ///
  /// In zh, this message translates to:
  /// **'+ 添加位域'**
  String get ch34xAddBitField;

  /// No description provided for @ch34xBitFieldFull.
  ///
  /// In zh, this message translates to:
  /// **'位域已满'**
  String get ch34xBitFieldFull;

  /// No description provided for @ch34xNoBitFieldHint.
  ///
  /// In zh, this message translates to:
  /// **'暂无位域，点击添加'**
  String get ch34xNoBitFieldHint;

  /// No description provided for @ch34xFieldName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get ch34xFieldName;

  /// No description provided for @ch34xFieldHighBit.
  ///
  /// In zh, this message translates to:
  /// **'高位'**
  String get ch34xFieldHighBit;

  /// No description provided for @ch34xFieldLowBit.
  ///
  /// In zh, this message translates to:
  /// **'低位'**
  String get ch34xFieldLowBit;

  /// No description provided for @ch34xFieldDescription.
  ///
  /// In zh, this message translates to:
  /// **'描述'**
  String get ch34xFieldDescription;

  /// No description provided for @ch34xRemoveBitFieldTooltip.
  ///
  /// In zh, this message translates to:
  /// **'移除位域'**
  String get ch34xRemoveBitFieldTooltip;

  /// No description provided for @ch34xReadAll.
  ///
  /// In zh, this message translates to:
  /// **'全部读取'**
  String get ch34xReadAll;

  /// No description provided for @ch34xWriteAll.
  ///
  /// In zh, this message translates to:
  /// **'全部写入'**
  String get ch34xWriteAll;

  /// No description provided for @ch34xRegModifiedUnsaved.
  ///
  /// In zh, this message translates to:
  /// **'已修改（未写入）'**
  String get ch34xRegModifiedUnsaved;

  /// No description provided for @ch34xDefaultValue.
  ///
  /// In zh, this message translates to:
  /// **'默认值'**
  String get ch34xDefaultValue;

  /// No description provided for @ch34xRead.
  ///
  /// In zh, this message translates to:
  /// **'读取'**
  String get ch34xRead;

  /// No description provided for @ch34xWrite.
  ///
  /// In zh, this message translates to:
  /// **'写入'**
  String get ch34xWrite;

  /// No description provided for @ch34xLoadRegMapTitle.
  ///
  /// In zh, this message translates to:
  /// **'加载芯片寄存器映射'**
  String get ch34xLoadRegMapTitle;

  /// No description provided for @ch34xLoadRegMapDesc.
  ///
  /// In zh, this message translates to:
  /// **'拖入 .xlsx 文件或点击下方按钮加载'**
  String get ch34xLoadRegMapDesc;

  /// No description provided for @ch34xLoadExcel.
  ///
  /// In zh, this message translates to:
  /// **'加载 Excel'**
  String get ch34xLoadExcel;

  /// No description provided for @ch34xLoadExcelTable.
  ///
  /// In zh, this message translates to:
  /// **'加载 Excel 配置表'**
  String get ch34xLoadExcelTable;

  /// No description provided for @ch34xSelectRegDetailHint.
  ///
  /// In zh, this message translates to:
  /// **'选中寄存器后查看详情'**
  String get ch34xSelectRegDetailHint;

  /// No description provided for @ch34xI2cConfigTitle.
  ///
  /// In zh, this message translates to:
  /// **'I2C 通信配置'**
  String get ch34xI2cConfigTitle;

  /// No description provided for @ch34xFieldRegAddr.
  ///
  /// In zh, this message translates to:
  /// **'寄存器地址'**
  String get ch34xFieldRegAddr;

  /// No description provided for @ch34xFieldReadLength.
  ///
  /// In zh, this message translates to:
  /// **'读取长度'**
  String get ch34xFieldReadLength;

  /// No description provided for @ch34xWriteDataHexLabel.
  ///
  /// In zh, this message translates to:
  /// **'写入数据 (HEX)'**
  String get ch34xWriteDataHexLabel;

  /// No description provided for @ch34xWriteDataHexPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'例如：1A FF 00'**
  String get ch34xWriteDataHexPlaceholder;

  /// No description provided for @ch34xBusScanTitle.
  ///
  /// In zh, this message translates to:
  /// **'I2C 设备探测'**
  String get ch34xBusScanTitle;

  /// No description provided for @ch34xStartScan.
  ///
  /// In zh, this message translates to:
  /// **'开始扫描'**
  String get ch34xStartScan;

  /// No description provided for @ch34xScanningProgress.
  ///
  /// In zh, this message translates to:
  /// **'扫描中… {progress}/128'**
  String ch34xScanningProgress(int progress);

  /// No description provided for @ch34xFoundDevices.
  ///
  /// In zh, this message translates to:
  /// **'发现 {count} 个设备'**
  String ch34xFoundDevices(int count);

  /// No description provided for @ch34xCommLogTitle.
  ///
  /// In zh, this message translates to:
  /// **'通信日志'**
  String get ch34xCommLogTitle;

  /// No description provided for @ch34xWaitingOp.
  ///
  /// In zh, this message translates to:
  /// **'等待操作…'**
  String get ch34xWaitingOp;

  /// No description provided for @commStatusSummary.
  ///
  /// In zh, this message translates to:
  /// **'接口通信 · {open} 个会话 · {connected} 个连接已打开'**
  String commStatusSummary(int open, int connected);

  /// No description provided for @commNoRecordsToLocate.
  ///
  /// In zh, this message translates to:
  /// **'当前会话暂无可定位的数据记录'**
  String get commNoRecordsToLocate;

  /// No description provided for @commResizeSendBarSemantics.
  ///
  /// In zh, this message translates to:
  /// **'调整发送区高度，双击复位'**
  String get commResizeSendBarSemantics;

  /// No description provided for @commResizeSidebarSemantics.
  ///
  /// In zh, this message translates to:
  /// **'调整会话栏宽度，双击复位'**
  String get commResizeSidebarSemantics;

  /// No description provided for @commExpandSessionListTooltip.
  ///
  /// In zh, this message translates to:
  /// **'展开会话列表'**
  String get commExpandSessionListTooltip;

  /// No description provided for @commExitFocusTooltip.
  ///
  /// In zh, this message translates to:
  /// **'退出专注模式 (F11)'**
  String get commExitFocusTooltip;

  /// No description provided for @commResizeGroupSemantics.
  ///
  /// In zh, this message translates to:
  /// **'调整会话组比例，双击复位'**
  String get commResizeGroupSemantics;

  /// No description provided for @commNewSessionTooltip.
  ///
  /// In zh, this message translates to:
  /// **'新建会话'**
  String get commNewSessionTooltip;

  /// No description provided for @commNoOpenSessionTitle.
  ///
  /// In zh, this message translates to:
  /// **'未打开通信会话'**
  String get commNoOpenSessionTitle;

  /// No description provided for @commNoOpenSessionDesc.
  ///
  /// In zh, this message translates to:
  /// **'双击右侧会话列表中的会话以打开'**
  String get commNoOpenSessionDesc;

  /// No description provided for @commPhaseOpen.
  ///
  /// In zh, this message translates to:
  /// **'已连接'**
  String get commPhaseOpen;

  /// No description provided for @commPhaseOpening.
  ///
  /// In zh, this message translates to:
  /// **'正在连接'**
  String get commPhaseOpening;

  /// No description provided for @commPhaseReconnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在重新连接'**
  String get commPhaseReconnecting;

  /// No description provided for @commPhaseListening.
  ///
  /// In zh, this message translates to:
  /// **'等待 TCP 客户端连接'**
  String get commPhaseListening;

  /// No description provided for @commPhaseDisconnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在断开'**
  String get commPhaseDisconnecting;

  /// No description provided for @commPhaseDisconnectFailed.
  ///
  /// In zh, this message translates to:
  /// **'断开失败'**
  String get commPhaseDisconnectFailed;

  /// No description provided for @commPhaseFailed.
  ///
  /// In zh, this message translates to:
  /// **'连接失败'**
  String get commPhaseFailed;

  /// No description provided for @commPhaseReleasing.
  ///
  /// In zh, this message translates to:
  /// **'正在释放连接资源'**
  String get commPhaseReleasing;

  /// No description provided for @commPhaseClosed.
  ///
  /// In zh, this message translates to:
  /// **'未连接'**
  String get commPhaseClosed;

  /// No description provided for @commCloseTabTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭 {title}'**
  String commCloseTabTooltip(String title);

  /// No description provided for @commSidebarTabSessions.
  ///
  /// In zh, this message translates to:
  /// **'会话'**
  String get commSidebarTabSessions;

  /// No description provided for @commSidebarTabQuickCommands.
  ///
  /// In zh, this message translates to:
  /// **'快捷指令'**
  String get commSidebarTabQuickCommands;

  /// No description provided for @commSidebarPanelOptionsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'面板选项'**
  String get commSidebarPanelOptionsTooltip;

  /// No description provided for @commSidebarSplit.
  ///
  /// In zh, this message translates to:
  /// **'拆分'**
  String get commSidebarSplit;

  /// No description provided for @commSidebarUnsplit.
  ///
  /// In zh, this message translates to:
  /// **'取消拆分'**
  String get commSidebarUnsplit;

  /// No description provided for @commSidebarClosePane.
  ///
  /// In zh, this message translates to:
  /// **'关闭当前窗口'**
  String get commSidebarClosePane;

  /// No description provided for @commCollapseSessionListTooltip.
  ///
  /// In zh, this message translates to:
  /// **'折叠会话列表'**
  String get commCollapseSessionListTooltip;

  /// No description provided for @commResizeToolHeightSemantics.
  ///
  /// In zh, this message translates to:
  /// **'调整工具区域高度，双击复位'**
  String get commResizeToolHeightSemantics;

  /// No description provided for @commDropSplitLeft.
  ///
  /// In zh, this message translates to:
  /// **'拆分到左侧'**
  String get commDropSplitLeft;

  /// No description provided for @commDropSplitRight.
  ///
  /// In zh, this message translates to:
  /// **'拆分到右侧'**
  String get commDropSplitRight;

  /// No description provided for @commDropSplitTop.
  ///
  /// In zh, this message translates to:
  /// **'拆分到上方'**
  String get commDropSplitTop;

  /// No description provided for @commDropSplitBottom.
  ///
  /// In zh, this message translates to:
  /// **'拆分到下方'**
  String get commDropSplitBottom;

  /// No description provided for @commDropMergeTabs.
  ///
  /// In zh, this message translates to:
  /// **'合并到标签页'**
  String get commDropMergeTabs;

  /// No description provided for @commActionNewSession.
  ///
  /// In zh, this message translates to:
  /// **'新建会话'**
  String get commActionNewSession;

  /// No description provided for @commActionOpenSession.
  ///
  /// In zh, this message translates to:
  /// **'打开会话'**
  String get commActionOpenSession;

  /// No description provided for @commActionDuplicateSession.
  ///
  /// In zh, this message translates to:
  /// **'复制会话'**
  String get commActionDuplicateSession;

  /// No description provided for @commActionDeleteSession.
  ///
  /// In zh, this message translates to:
  /// **'删除会话'**
  String get commActionDeleteSession;

  /// No description provided for @commActionSessionConfig.
  ///
  /// In zh, this message translates to:
  /// **'会话配置'**
  String get commActionSessionConfig;

  /// No description provided for @commDuplicateNameSuffix.
  ///
  /// In zh, this message translates to:
  /// **'{name}（副本）'**
  String commDuplicateNameSuffix(String name);

  /// No description provided for @commErrColorFormat.
  ///
  /// In zh, this message translates to:
  /// **'请输入六位十六进制颜色，例如 #3A78D4'**
  String get commErrColorFormat;

  /// No description provided for @commErrSessionDeleted.
  ///
  /// In zh, this message translates to:
  /// **'会话已删除'**
  String get commErrSessionDeleted;

  /// No description provided for @commErrSessionChanged.
  ///
  /// In zh, this message translates to:
  /// **'会话配置已变更，请重新打开'**
  String get commErrSessionChanged;

  /// No description provided for @commEditDisconnectHint.
  ///
  /// In zh, this message translates to:
  /// **'请在会话中断开连接后再编辑。'**
  String get commEditDisconnectHint;

  /// No description provided for @commFilterPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'筛选'**
  String get commFilterPlaceholder;

  /// No description provided for @commClearFilterSemantics.
  ///
  /// In zh, this message translates to:
  /// **'清空筛选'**
  String get commClearFilterSemantics;

  /// No description provided for @commToolbarConnectedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'已连接 · 点击断开'**
  String get commToolbarConnectedTooltip;

  /// No description provided for @commToolbarReconnectingTooltip.
  ///
  /// In zh, this message translates to:
  /// **'已断开（{detail}）· 点击停止'**
  String commToolbarReconnectingTooltip(String detail);

  /// No description provided for @commToolbarConnectingTooltip.
  ///
  /// In zh, this message translates to:
  /// **'正在连接 · 点击取消'**
  String get commToolbarConnectingTooltip;

  /// No description provided for @commToolbarListeningTooltip.
  ///
  /// In zh, this message translates to:
  /// **'正在监听 · 点击停止'**
  String get commToolbarListeningTooltip;

  /// No description provided for @commToolbarDisconnectedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'未连接 · 点击连接'**
  String get commToolbarDisconnectedTooltip;

  /// No description provided for @commToolbarTrafficTooltip.
  ///
  /// In zh, this message translates to:
  /// **'接收 {rxBytes} B ({rxPackets} 次) · 发送 {txBytes} B ({txPackets} 次){chartHint}'**
  String commToolbarTrafficTooltip(
    int rxBytes,
    int rxPackets,
    int txBytes,
    int txPackets,
    String chartHint,
  );

  /// No description provided for @commToolbarTrafficCloseHint.
  ///
  /// In zh, this message translates to:
  /// **' · 点击关闭流量统计图表'**
  String get commToolbarTrafficCloseHint;

  /// No description provided for @commToolbarTrafficOpenHint.
  ///
  /// In zh, this message translates to:
  /// **' · 点击查看流量统计图表'**
  String get commToolbarTrafficOpenHint;

  /// No description provided for @commToolbarCloseChartSemantics.
  ///
  /// In zh, this message translates to:
  /// **'关闭流量统计图表'**
  String get commToolbarCloseChartSemantics;

  /// No description provided for @commToolbarOpenChartSemantics.
  ///
  /// In zh, this message translates to:
  /// **'查看流量统计图表'**
  String get commToolbarOpenChartSemantics;

  /// No description provided for @commModeDebug.
  ///
  /// In zh, this message translates to:
  /// **'调试'**
  String get commModeDebug;

  /// No description provided for @commModeTerminal.
  ///
  /// In zh, this message translates to:
  /// **'终端'**
  String get commModeTerminal;

  /// No description provided for @commSearchCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭查找'**
  String get commSearchCloseTooltip;

  /// No description provided for @commHistoryWriteErrorToast.
  ///
  /// In zh, this message translates to:
  /// **'{error}。请检查磁盘空间和写入权限，再右键选择「恢复记录」。'**
  String commHistoryWriteErrorToast(String error);

  /// No description provided for @commHistoryGapMissedToast.
  ///
  /// In zh, this message translates to:
  /// **'历史有缺口 · 覆盖 {missed} 条接收记录'**
  String commHistoryGapMissedToast(int missed);

  /// No description provided for @commHistoryGapOverrunToast.
  ///
  /// In zh, this message translates to:
  /// **'历史有缺口 · 串口接收溢出 {overruns} 次'**
  String commHistoryGapOverrunToast(int overruns);

  /// No description provided for @commSerialPortEmpty.
  ///
  /// In zh, this message translates to:
  /// **'未发现可用串口，可手动输入串口名'**
  String get commSerialPortEmpty;

  /// No description provided for @commSerialPortPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'选择或输入串口'**
  String get commSerialPortPlaceholder;

  /// No description provided for @commSerialPortSelectTooltip.
  ///
  /// In zh, this message translates to:
  /// **'选择串口'**
  String get commSerialPortSelectTooltip;

  /// No description provided for @commBaudRateInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的正整数'**
  String get commBaudRateInvalid;

  /// No description provided for @commBaudRatePresetsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'常用波特率'**
  String get commBaudRatePresetsTooltip;

  /// No description provided for @commNoSavedParserProtocols.
  ///
  /// In zh, this message translates to:
  /// **'协议库中暂无已保存的解析协议，请先在协议编辑页保存'**
  String get commNoSavedParserProtocols;

  /// No description provided for @commSelectParserProtocolTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择解析协议'**
  String get commSelectParserProtocolTitle;

  /// No description provided for @commHistoryRotatedToast.
  ///
  /// In zh, this message translates to:
  /// **'部分较早历史已轮换'**
  String get commHistoryRotatedToast;

  /// No description provided for @commHistoryScrollbarSemantics.
  ///
  /// In zh, this message translates to:
  /// **'会话历史滚动条'**
  String get commHistoryScrollbarSemantics;

  /// No description provided for @commReadHistoryFailed.
  ///
  /// In zh, this message translates to:
  /// **'读取历史失败：{error}'**
  String commReadHistoryFailed(String error);

  /// No description provided for @commClearHistoryFailed.
  ///
  /// In zh, this message translates to:
  /// **'清空历史失败：{error}'**
  String commClearHistoryFailed(String error);

  /// No description provided for @commFrameGapRangeError.
  ///
  /// In zh, this message translates to:
  /// **'请输入 {min} ~ {max} 之间的整数'**
  String commFrameGapRangeError(int min, int max);

  /// No description provided for @commPausedBadge.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get commPausedBadge;

  /// No description provided for @commPausedBadgeWithCount.
  ///
  /// In zh, this message translates to:
  /// **'已暂停 +{count}'**
  String commPausedBadgeWithCount(int count);

  /// No description provided for @commJumpToLatest.
  ///
  /// In zh, this message translates to:
  /// **'回到最新'**
  String get commJumpToLatest;

  /// No description provided for @commSearchHexPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'HEX 如 AA 55'**
  String get commSearchHexPlaceholder;

  /// No description provided for @commSearchHistoryPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'跨历史查找…'**
  String get commSearchHistoryPlaceholder;

  /// No description provided for @commSearchMatchModeTooltip.
  ///
  /// In zh, this message translates to:
  /// **'匹配模式'**
  String get commSearchMatchModeTooltip;

  /// No description provided for @commSearchDirectionTooltip.
  ///
  /// In zh, this message translates to:
  /// **'方向筛选'**
  String get commSearchDirectionTooltip;

  /// No description provided for @commCopyNoBytes.
  ///
  /// In zh, this message translates to:
  /// **'选中报文没有可复制的字节'**
  String get commCopyNoBytes;

  /// No description provided for @commCopiedBytesToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制 {count} 字节 ({format})'**
  String commCopiedBytesToast(int count, String format);

  /// No description provided for @commFormatText.
  ///
  /// In zh, this message translates to:
  /// **'文本'**
  String get commFormatText;

  /// No description provided for @commFormatHexAscii.
  ///
  /// In zh, this message translates to:
  /// **'HEX+ASCII（并排对照）'**
  String get commFormatHexAscii;

  /// No description provided for @commMenuFindShortcut.
  ///
  /// In zh, this message translates to:
  /// **'查找 (Ctrl+Shift+F)'**
  String get commMenuFindShortcut;

  /// No description provided for @commMenuPauseDisplay.
  ///
  /// In zh, this message translates to:
  /// **'暂停显示'**
  String get commMenuPauseDisplay;

  /// No description provided for @commMenuPauseDisplayBacklog.
  ///
  /// In zh, this message translates to:
  /// **'暂停显示 (+{count})'**
  String commMenuPauseDisplayBacklog(int count);

  /// No description provided for @commMenuDisplayFormat.
  ///
  /// In zh, this message translates to:
  /// **'显示格式'**
  String get commMenuDisplayFormat;

  /// No description provided for @commMenuTextEncoding.
  ///
  /// In zh, this message translates to:
  /// **'文本编码'**
  String get commMenuTextEncoding;

  /// No description provided for @commMenuFramingMode.
  ///
  /// In zh, this message translates to:
  /// **'分包方式'**
  String get commMenuFramingMode;

  /// No description provided for @commMenuSelectParserProtocol.
  ///
  /// In zh, this message translates to:
  /// **'选择解析协议…'**
  String get commMenuSelectParserProtocol;

  /// No description provided for @commMenuTimeoutLabel.
  ///
  /// In zh, this message translates to:
  /// **'超时时间'**
  String get commMenuTimeoutLabel;

  /// No description provided for @commMenuViewOptions.
  ///
  /// In zh, this message translates to:
  /// **'视图选项'**
  String get commMenuViewOptions;

  /// No description provided for @commMenuWordWrap.
  ///
  /// In zh, this message translates to:
  /// **'自动换行'**
  String get commMenuWordWrap;

  /// No description provided for @commMenuHideReceive.
  ///
  /// In zh, this message translates to:
  /// **'隐藏接收'**
  String get commMenuHideReceive;

  /// No description provided for @commMenuFollowLatest.
  ///
  /// In zh, this message translates to:
  /// **'跟随最新数据'**
  String get commMenuFollowLatest;

  /// No description provided for @commMenuClearSession.
  ///
  /// In zh, this message translates to:
  /// **'清空会话'**
  String get commMenuClearSession;

  /// No description provided for @commExportDoneToast.
  ///
  /// In zh, this message translates to:
  /// **'导出完成（{bytes} B）'**
  String commExportDoneToast(int bytes);

  /// No description provided for @commExportFailedToast.
  ///
  /// In zh, this message translates to:
  /// **'导出失败：{error}'**
  String commExportFailedToast(String error);

  /// No description provided for @commMenuSessionMode.
  ///
  /// In zh, this message translates to:
  /// **'会话模式'**
  String get commMenuSessionMode;

  /// No description provided for @commMenuGutter.
  ///
  /// In zh, this message translates to:
  /// **'左边距栏'**
  String get commMenuGutter;

  /// No description provided for @commMenuGutterBlank.
  ///
  /// In zh, this message translates to:
  /// **'空白'**
  String get commMenuGutterBlank;

  /// No description provided for @commMenuGutterLineNo.
  ///
  /// In zh, this message translates to:
  /// **'行号'**
  String get commMenuGutterLineNo;

  /// No description provided for @commMenuGutterSymbol.
  ///
  /// In zh, this message translates to:
  /// **'符号'**
  String get commMenuGutterSymbol;

  /// No description provided for @commMenuGutterArrows.
  ///
  /// In zh, this message translates to:
  /// **'使用收发箭头'**
  String get commMenuGutterArrows;

  /// No description provided for @commMenuGutterTimestamp.
  ///
  /// In zh, this message translates to:
  /// **'时间戳'**
  String get commMenuGutterTimestamp;

  /// No description provided for @commMenuGutterTimestampMs.
  ///
  /// In zh, this message translates to:
  /// **'时间戳显示毫秒'**
  String get commMenuGutterTimestampMs;

  /// No description provided for @commMenuGutterWidePadding.
  ///
  /// In zh, this message translates to:
  /// **'加宽左侧空白'**
  String get commMenuGutterWidePadding;

  /// No description provided for @commMenuFontZoom.
  ///
  /// In zh, this message translates to:
  /// **'字号缩放'**
  String get commMenuFontZoom;

  /// No description provided for @commMenuZoomIn.
  ///
  /// In zh, this message translates to:
  /// **'放大字号'**
  String get commMenuZoomIn;

  /// No description provided for @commMenuZoomOut.
  ///
  /// In zh, this message translates to:
  /// **'缩小字号'**
  String get commMenuZoomOut;

  /// No description provided for @commMenuZoomReset.
  ///
  /// In zh, this message translates to:
  /// **'重置字号'**
  String get commMenuZoomReset;

  /// No description provided for @commMenuRecoverHistory.
  ///
  /// In zh, this message translates to:
  /// **'恢复记录'**
  String get commMenuRecoverHistory;

  /// No description provided for @commMenuSessionLayout.
  ///
  /// In zh, this message translates to:
  /// **'会话组布局'**
  String get commMenuSessionLayout;

  /// No description provided for @commMenuFocusMode.
  ///
  /// In zh, this message translates to:
  /// **'专注模式 (F11)'**
  String get commMenuFocusMode;

  /// No description provided for @commMenuSplitRight.
  ///
  /// In zh, this message translates to:
  /// **'向右拆分'**
  String get commMenuSplitRight;

  /// No description provided for @commMenuSplitDown.
  ///
  /// In zh, this message translates to:
  /// **'向下拆分'**
  String get commMenuSplitDown;

  /// No description provided for @commMenuMergeGroups.
  ///
  /// In zh, this message translates to:
  /// **'合并会话组'**
  String get commMenuMergeGroups;

  /// No description provided for @commProtocolLogSavedPath.
  ///
  /// In zh, this message translates to:
  /// **'保存路径：{path}'**
  String commProtocolLogSavedPath(String path);

  /// No description provided for @commProtocolLogReason.
  ///
  /// In zh, this message translates to:
  /// **'状态说明：{reason}'**
  String commProtocolLogReason(String reason);

  /// No description provided for @commProtocolLogCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制协议日志'**
  String get commProtocolLogCopied;

  /// No description provided for @commProtocolLogTitle.
  ///
  /// In zh, this message translates to:
  /// **'协议日志'**
  String get commProtocolLogTitle;

  /// No description provided for @commProtocolLogCopyTooltip.
  ///
  /// In zh, this message translates to:
  /// **'复制日志'**
  String get commProtocolLogCopyTooltip;

  /// No description provided for @commProtocolLogCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'关闭协议日志'**
  String get commProtocolLogCloseTooltip;

  /// No description provided for @commProtocolLogEmptyIdle.
  ///
  /// In zh, this message translates to:
  /// **'暂无协议日志，启动传输后在此实时查看打印'**
  String get commProtocolLogEmptyIdle;

  /// No description provided for @commProtocolLogEmptyRunning.
  ///
  /// In zh, this message translates to:
  /// **'当前任务暂无日志打印'**
  String get commProtocolLogEmptyRunning;

  /// No description provided for @commProtocolLogJumpTooltip.
  ///
  /// In zh, this message translates to:
  /// **'双击定位数据区到该时间戳'**
  String get commProtocolLogJumpTooltip;

  /// No description provided for @rttControlFailed.
  ///
  /// In zh, this message translates to:
  /// **'RTT 控制失败：{error}'**
  String rttControlFailed(String error);

  /// No description provided for @rttAllLabel.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get rttAllLabel;

  /// No description provided for @rttTerminalCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 终端'**
  String rttTerminalCount(int count);

  /// No description provided for @rttSourceUnconfirmed.
  ///
  /// In zh, this message translates to:
  /// **'[RTT 来源未确认]'**
  String get rttSourceUnconfirmed;

  /// No description provided for @rttSelectUp.
  ///
  /// In zh, this message translates to:
  /// **'上行通道'**
  String get rttSelectUp;

  /// No description provided for @rttSelectDown.
  ///
  /// In zh, this message translates to:
  /// **'下行通道'**
  String get rttSelectDown;

  /// No description provided for @rttReadOnly.
  ///
  /// In zh, this message translates to:
  /// **'只读，未选择可用的下行通道'**
  String get rttReadOnly;

  /// No description provided for @rttUpUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'上行通道不可用，请重新选择'**
  String get rttUpUnavailable;

  /// No description provided for @rttSwitchPending.
  ///
  /// In zh, this message translates to:
  /// **'正在切换通道，请稍候'**
  String get rttSwitchPending;

  /// No description provided for @rttUnconfirmed.
  ///
  /// In zh, this message translates to:
  /// **'RTT 通道未确认，已暂停发送，请重新连接'**
  String get rttUnconfirmed;

  /// No description provided for @rttChannelUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无可用通道'**
  String get rttChannelUnavailable;

  /// No description provided for @rttSelectChannel.
  ///
  /// In zh, this message translates to:
  /// **'请选择通道'**
  String get rttSelectChannel;

  /// No description provided for @rttChannelsBusy.
  ///
  /// In zh, this message translates to:
  /// **'当前连接正在执行任务或已被桥接客户端占用，请稍后再切换通道'**
  String get rttChannelsBusy;

  /// No description provided for @rttChannelRejected.
  ///
  /// In zh, this message translates to:
  /// **'驱动拒绝切换，保留原通道'**
  String get rttChannelRejected;

  /// No description provided for @rttPreferenceFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法保存失焦释放设置'**
  String get rttPreferenceFailed;

  /// No description provided for @rttResumeFailed.
  ///
  /// In zh, this message translates to:
  /// **'探针恢复失败：{error}'**
  String rttResumeFailed(String error);

  /// No description provided for @rttReleaseFailed.
  ///
  /// In zh, this message translates to:
  /// **'探针释放失败：{error}'**
  String rttReleaseFailed(String error);

  /// No description provided for @rttChannelsTitle.
  ///
  /// In zh, this message translates to:
  /// **'RTT 通道'**
  String get rttChannelsTitle;

  /// No description provided for @rttChannel0Label.
  ///
  /// In zh, this message translates to:
  /// **'Ch0 · Terminal (含虚拟终端)'**
  String get rttChannel0Label;

  /// No description provided for @rttChannelRawLabel.
  ///
  /// In zh, this message translates to:
  /// **'Ch{index} · 原始通道'**
  String rttChannelRawLabel(int index);

  /// No description provided for @rttVtFilterTitle.
  ///
  /// In zh, this message translates to:
  /// **'虚拟终端过滤 (Ch0)'**
  String get rttVtFilterTitle;

  /// No description provided for @rttVtFilterSelected.
  ///
  /// In zh, this message translates to:
  /// **'虚拟终端过滤 (已选 {count} 项)'**
  String rttVtFilterSelected(int count);

  /// No description provided for @rttTargetControlTitle.
  ///
  /// In zh, this message translates to:
  /// **'目标控制'**
  String get rttTargetControlTitle;

  /// No description provided for @rttRescanCb.
  ///
  /// In zh, this message translates to:
  /// **'重扫 CB'**
  String get rttRescanCb;

  /// No description provided for @rttStopLocalServer.
  ///
  /// In zh, this message translates to:
  /// **'停止本地 RTT Server :{port} ({clients})'**
  String rttStopLocalServer(int port, int clients);

  /// No description provided for @rttStartLocalServer.
  ///
  /// In zh, this message translates to:
  /// **'开启本地 RTT Server 共享 (:19021)'**
  String get rttStartLocalServer;

  /// No description provided for @rttVtSemantics.
  ///
  /// In zh, this message translates to:
  /// **'虚拟终端 {label}'**
  String rttVtSemantics(String label);

  /// No description provided for @rttToolbarTooltip.
  ///
  /// In zh, this message translates to:
  /// **'RTT 运行时控制（通道 / 虚拟终端 / Reset / Halt）'**
  String get rttToolbarTooltip;

  /// No description provided for @rttToolbarSemantics.
  ///
  /// In zh, this message translates to:
  /// **'RTT 控制菜单 {label}'**
  String rttToolbarSemantics(String label);

  /// No description provided for @rttPickerTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择目标芯片'**
  String get rttPickerTitle;

  /// No description provided for @rttPickerSummary.
  ///
  /// In zh, this message translates to:
  /// **'{source} · {count} 颗'**
  String rttPickerSummary(String source, int count);

  /// No description provided for @rttPickerReloadTooltip.
  ///
  /// In zh, this message translates to:
  /// **'重新读取芯片库'**
  String get rttPickerReloadTooltip;

  /// No description provided for @rttPickerAllVendors.
  ///
  /// In zh, this message translates to:
  /// **'全部厂商'**
  String get rttPickerAllVendors;

  /// No description provided for @rttPickerSearchPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入芯片型号筛选（如 APM32F107 / STM32F4）'**
  String get rttPickerSearchPlaceholder;

  /// No description provided for @rttPickerAllCores.
  ///
  /// In zh, this message translates to:
  /// **'全部内核'**
  String get rttPickerAllCores;

  /// No description provided for @rttPickerColVendor.
  ///
  /// In zh, this message translates to:
  /// **'厂商'**
  String get rttPickerColVendor;

  /// No description provided for @rttPickerColDevice.
  ///
  /// In zh, this message translates to:
  /// **'芯片型号'**
  String get rttPickerColDevice;

  /// No description provided for @rttPickerColCore.
  ///
  /// In zh, this message translates to:
  /// **'内核'**
  String get rttPickerColCore;

  /// No description provided for @rttPickerLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在读取芯片库…'**
  String get rttPickerLoading;

  /// No description provided for @rttPickerLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'读取失败'**
  String get rttPickerLoadFailed;

  /// No description provided for @rttPickerMatchedCount.
  ///
  /// In zh, this message translates to:
  /// **'已匹配 {matched} / {total} 颗芯片{selected}'**
  String rttPickerMatchedCount(int matched, int total, String selected);

  /// No description provided for @rttPickerSelectedSuffix.
  ///
  /// In zh, this message translates to:
  /// **' · 当前已选：{name}'**
  String rttPickerSelectedSuffix(String name);

  /// No description provided for @rttPickerLoadErrorTitle.
  ///
  /// In zh, this message translates to:
  /// **'无法加载芯片列表'**
  String get rttPickerLoadErrorTitle;

  /// No description provided for @rttPickerEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配的芯片'**
  String get rttPickerEmptyTitle;

  /// No description provided for @rttPickerEmptyDesc.
  ///
  /// In zh, this message translates to:
  /// **'请调整厂商、内核或型号关键词，或在表单中直接手动输入型号'**
  String get rttPickerEmptyDesc;

  /// No description provided for @connProtoTcpClient.
  ///
  /// In zh, this message translates to:
  /// **'TCP 客户端'**
  String get connProtoTcpClient;

  /// No description provided for @connProtoTcpServer.
  ///
  /// In zh, this message translates to:
  /// **'TCP 服务端'**
  String get connProtoTcpServer;

  /// No description provided for @connSerialPrefix.
  ///
  /// In zh, this message translates to:
  /// **'串口 · {text}'**
  String connSerialPrefix(String text);

  /// No description provided for @connSerialManual.
  ///
  /// In zh, this message translates to:
  /// **'串口 · 手动输入'**
  String get connSerialManual;

  /// No description provided for @connNicPrefix.
  ///
  /// In zh, this message translates to:
  /// **'网卡 · {text}'**
  String connNicPrefix(String text);

  /// No description provided for @connSerialInterface.
  ///
  /// In zh, this message translates to:
  /// **'串口接口'**
  String get connSerialInterface;

  /// No description provided for @connNicInterface.
  ///
  /// In zh, this message translates to:
  /// **'网卡接口'**
  String get connNicInterface;

  /// No description provided for @connRefreshInterfacesTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新接口列表'**
  String get connRefreshInterfacesTooltip;

  /// No description provided for @connLocalPortRangeError.
  ///
  /// In zh, this message translates to:
  /// **'{protocol}本地端口须为 0 至 65535'**
  String connLocalPortRangeError(String protocol);

  /// No description provided for @connFieldRequired.
  ///
  /// In zh, this message translates to:
  /// **'请填写{label}'**
  String connFieldRequired(String label);

  /// No description provided for @connFieldIntegerRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入整数'**
  String get connFieldIntegerRequired;

  /// No description provided for @connInterfaceProtocol.
  ///
  /// In zh, this message translates to:
  /// **'接口协议'**
  String get connInterfaceProtocol;

  /// No description provided for @connSectionBusAttributes.
  ///
  /// In zh, this message translates to:
  /// **'总线属性'**
  String get connSectionBusAttributes;

  /// No description provided for @connFieldSerialPort.
  ///
  /// In zh, this message translates to:
  /// **'串口名称'**
  String get connFieldSerialPort;

  /// No description provided for @connFieldSerialPortHint.
  ///
  /// In zh, this message translates to:
  /// **'例如 COM3'**
  String get connFieldSerialPortHint;

  /// No description provided for @connFieldBaudRate.
  ///
  /// In zh, this message translates to:
  /// **'波特率'**
  String get connFieldBaudRate;

  /// No description provided for @connFieldDataBits.
  ///
  /// In zh, this message translates to:
  /// **'数据位'**
  String get connFieldDataBits;

  /// No description provided for @connFieldStopBits.
  ///
  /// In zh, this message translates to:
  /// **'停止位'**
  String get connFieldStopBits;

  /// No description provided for @connFieldParity.
  ///
  /// In zh, this message translates to:
  /// **'校验位'**
  String get connFieldParity;

  /// No description provided for @connFieldFlowControl.
  ///
  /// In zh, this message translates to:
  /// **'流控'**
  String get connFieldFlowControl;

  /// No description provided for @connSectionLinkParams.
  ///
  /// In zh, this message translates to:
  /// **'连接参数'**
  String get connSectionLinkParams;

  /// No description provided for @connFieldLocalIp.
  ///
  /// In zh, this message translates to:
  /// **'本地 IP'**
  String get connFieldLocalIp;

  /// No description provided for @connFieldAutoSelect.
  ///
  /// In zh, this message translates to:
  /// **'自动选择'**
  String get connFieldAutoSelect;

  /// No description provided for @connFieldLocalPortAuto.
  ///
  /// In zh, this message translates to:
  /// **'本地端口（0 或留空自动）'**
  String get connFieldLocalPortAuto;

  /// No description provided for @connFieldRemoteHost.
  ///
  /// In zh, this message translates to:
  /// **'远端地址'**
  String get connFieldRemoteHost;

  /// No description provided for @connFieldRemotePort.
  ///
  /// In zh, this message translates to:
  /// **'远端端口'**
  String get connFieldRemotePort;

  /// No description provided for @connFieldAutoReconnect.
  ///
  /// In zh, this message translates to:
  /// **'自动重连'**
  String get connFieldAutoReconnect;

  /// No description provided for @connFieldUdpBroadcast.
  ///
  /// In zh, this message translates to:
  /// **'UDP 广播'**
  String get connFieldUdpBroadcast;

  /// No description provided for @connFieldDestHost.
  ///
  /// In zh, this message translates to:
  /// **'目的地址'**
  String get connFieldDestHost;

  /// No description provided for @connFieldDestPort.
  ///
  /// In zh, this message translates to:
  /// **'目的端口'**
  String get connFieldDestPort;

  /// No description provided for @connFieldSessionNameOptional.
  ///
  /// In zh, this message translates to:
  /// **'会话名称（可选）'**
  String get connFieldSessionNameOptional;

  /// No description provided for @connFieldSessionNameHint.
  ///
  /// In zh, this message translates to:
  /// **'留空将使用接口名称'**
  String get connFieldSessionNameHint;

  /// No description provided for @connTabSerial.
  ///
  /// In zh, this message translates to:
  /// **'串口'**
  String get connTabSerial;

  /// No description provided for @connTabNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络'**
  String get connTabNetwork;

  /// No description provided for @rttSectionBackend.
  ///
  /// In zh, this message translates to:
  /// **'驱动后端'**
  String get rttSectionBackend;

  /// No description provided for @rttHintDetectingDll.
  ///
  /// In zh, this message translates to:
  /// **'（正在检测本机 DLL…）'**
  String get rttHintDetectingDll;

  /// No description provided for @rttHintDllDetected.
  ///
  /// In zh, this message translates to:
  /// **'（推荐 · 已探测本机 DLL{version}）'**
  String rttHintDllDetected(String version);

  /// No description provided for @rttHintDllNotFound.
  ///
  /// In zh, this message translates to:
  /// **'（未检测到本机 DLL）'**
  String get rttHintDllNotFound;

  /// No description provided for @rttHintDetecting.
  ///
  /// In zh, this message translates to:
  /// **'（正在检测…）'**
  String get rttHintDetecting;

  /// No description provided for @rttHintProbesReady.
  ///
  /// In zh, this message translates to:
  /// **'（已就绪 · {count} 个探针）'**
  String rttHintProbesReady(int count);

  /// No description provided for @rttHintSidecarMissing.
  ///
  /// In zh, this message translates to:
  /// **'（未检测到 Sidecar）'**
  String get rttHintSidecarMissing;

  /// No description provided for @rttFieldBackendMode.
  ///
  /// In zh, this message translates to:
  /// **'连接方式'**
  String get rttFieldBackendMode;

  /// No description provided for @rttBackendTcpServerDetail.
  ///
  /// In zh, this message translates to:
  /// **'本地 RTT Server (TCP · 支持 IDE 调试共存)'**
  String get rttBackendTcpServerDetail;

  /// No description provided for @rttRefreshProbeStatusTooltip.
  ///
  /// In zh, this message translates to:
  /// **'刷新探针与 DLL 探测状态'**
  String get rttRefreshProbeStatusTooltip;

  /// No description provided for @rttSectionLocalServerParams.
  ///
  /// In zh, this message translates to:
  /// **'本地 RTT Server 参数'**
  String get rttSectionLocalServerParams;

  /// No description provided for @rttSectionJlinkProbeTarget.
  ///
  /// In zh, this message translates to:
  /// **'J-Link 探针与目标'**
  String get rttSectionJlinkProbeTarget;

  /// No description provided for @rttSectionProbeRsProbeTarget.
  ///
  /// In zh, this message translates to:
  /// **'probe-rs 探针与目标'**
  String get rttSectionProbeRsProbeTarget;

  /// No description provided for @rttFieldTargetDevice.
  ///
  /// In zh, this message translates to:
  /// **'目标芯片型号'**
  String get rttFieldTargetDevice;

  /// No description provided for @rttFieldTargetDeviceHint.
  ///
  /// In zh, this message translates to:
  /// **'例如 STM32F407VG'**
  String get rttFieldTargetDeviceHint;

  /// No description provided for @rttPickDeviceTooltip.
  ///
  /// In zh, this message translates to:
  /// **'从芯片库选择目标芯片'**
  String get rttPickDeviceTooltip;

  /// No description provided for @rttFieldProbeSerialOptional.
  ///
  /// In zh, this message translates to:
  /// **'探针序列号（可选）'**
  String get rttFieldProbeSerialOptional;

  /// No description provided for @rttFieldProbeSerialHint.
  ///
  /// In zh, this message translates to:
  /// **'留空自动连接首个探针'**
  String get rttFieldProbeSerialHint;

  /// No description provided for @rttFieldDebugInterface.
  ///
  /// In zh, this message translates to:
  /// **'调试接口'**
  String get rttFieldDebugInterface;

  /// No description provided for @rttFieldDebugSpeed.
  ///
  /// In zh, this message translates to:
  /// **'调试速率'**
  String get rttFieldDebugSpeed;

  /// No description provided for @rttFieldJlinkDllPathOptional.
  ///
  /// In zh, this message translates to:
  /// **'JLink_x64.dll 路径（可选）'**
  String get rttFieldJlinkDllPathOptional;

  /// No description provided for @rttFieldJlinkDllAutoDetected.
  ///
  /// In zh, this message translates to:
  /// **'已自动探测：{path}'**
  String rttFieldJlinkDllAutoDetected(String path);

  /// No description provided for @rttFieldJlinkDllAutoHint.
  ///
  /// In zh, this message translates to:
  /// **'留空自动从本机 SEGGER 安装目录探测'**
  String get rttFieldJlinkDllAutoHint;

  /// No description provided for @rttFieldHotAttach.
  ///
  /// In zh, this message translates to:
  /// **'无侵入热挂接（连接时不复位目标芯片）'**
  String get rttFieldHotAttach;

  /// No description provided for @rttAutoFirstProbe.
  ///
  /// In zh, this message translates to:
  /// **'自动连接首个可用探针'**
  String get rttAutoFirstProbe;

  /// No description provided for @rttAutoFirstProbeCount.
  ///
  /// In zh, this message translates to:
  /// **'自动连接首个可用探针（共 {count} 个）'**
  String rttAutoFirstProbeCount(int count);

  /// No description provided for @rttProbeSelectedPrefix.
  ///
  /// In zh, this message translates to:
  /// **'已指定 · {probe}'**
  String rttProbeSelectedPrefix(String probe);

  /// No description provided for @rttFieldDiscoveredProbes.
  ///
  /// In zh, this message translates to:
  /// **'已发现的调试探针（CMSIS-DAP / ST-Link / ESP-JTAG / WCH-Link）'**
  String get rttFieldDiscoveredProbes;

  /// No description provided for @rttProbeRsJlinkWarning.
  ///
  /// In zh, this message translates to:
  /// **'提示：probe-rs 连接 J-Link 需使用 Zadig 切换 WinUSB 驱动（会影响 Keil/Ozone）；如用官方驱动推荐切回「J-Link DLL 直连」。'**
  String get rttProbeRsJlinkWarning;

  /// No description provided for @rttAutoReconnectTcp.
  ///
  /// In zh, this message translates to:
  /// **'断开后自动重连（IDE 重启 RTT Server 后自动续接）'**
  String get rttAutoReconnectTcp;

  /// No description provided for @rttAutoReconnectUsb.
  ///
  /// In zh, this message translates to:
  /// **'USB 断开后自动重连（重新接入 USB 后自动续接；烧录/复位默认自动续接）'**
  String get rttAutoReconnectUsb;

  /// No description provided for @rttSectionControlBlockChannels.
  ///
  /// In zh, this message translates to:
  /// **'RTT 控制块与通道'**
  String get rttSectionControlBlockChannels;

  /// No description provided for @rttFieldCbLocation.
  ///
  /// In zh, this message translates to:
  /// **'控制块定位 (_SEGGER_RTT)'**
  String get rttFieldCbLocation;

  /// No description provided for @rttFieldUpChannel.
  ///
  /// In zh, this message translates to:
  /// **'Up 通道'**
  String get rttFieldUpChannel;

  /// No description provided for @rttFieldDownChannel.
  ///
  /// In zh, this message translates to:
  /// **'Down 通道'**
  String get rttFieldDownChannel;

  /// No description provided for @rttFieldCbAddressHex.
  ///
  /// In zh, this message translates to:
  /// **'控制块地址 (HEX)'**
  String get rttFieldCbAddressHex;

  /// No description provided for @rttFieldCbAddressHint.
  ///
  /// In zh, this message translates to:
  /// **'例如 0x20001240'**
  String get rttFieldCbAddressHint;

  /// No description provided for @rttFieldScanStartAddr.
  ///
  /// In zh, this message translates to:
  /// **'扫描起始地址'**
  String get rttFieldScanStartAddr;

  /// No description provided for @rttFieldScanSize.
  ///
  /// In zh, this message translates to:
  /// **'扫描大小'**
  String get rttFieldScanSize;

  /// No description provided for @rttFieldElfPath.
  ///
  /// In zh, this message translates to:
  /// **'固件 .elf 路径'**
  String get rttFieldElfPath;

  /// No description provided for @rttFieldElfPathHint.
  ///
  /// In zh, this message translates to:
  /// **'例如 build/firmware.elf'**
  String get rttFieldElfPathHint;

  /// No description provided for @rttElfServerNote.
  ///
  /// In zh, this message translates to:
  /// **'本地解析 _SEGGER_RTT，服务器须支持 SetRTTAddr 指令。'**
  String get rttElfServerNote;

  /// No description provided for @trafficChartNotReady.
  ///
  /// In zh, this message translates to:
  /// **'图表画布尚未就绪，请稍后重试'**
  String get trafficChartNotReady;

  /// No description provided for @trafficPngEncodeFailed.
  ///
  /// In zh, this message translates to:
  /// **'PNG 图像编码失败'**
  String get trafficPngEncodeFailed;

  /// No description provided for @trafficExportedToast.
  ///
  /// In zh, this message translates to:
  /// **'已导出 {format}（{size}）'**
  String trafficExportedToast(String format, String size);

  /// No description provided for @trafficBackTooltip.
  ///
  /// In zh, this message translates to:
  /// **'返回数据区 (Esc)'**
  String get trafficBackTooltip;

  /// No description provided for @trafficBackSemantics.
  ///
  /// In zh, this message translates to:
  /// **'返回数据区'**
  String get trafficBackSemantics;

  /// No description provided for @trafficBackButton.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get trafficBackButton;

  /// No description provided for @trafficTitle.
  ///
  /// In zh, this message translates to:
  /// **'流量统计'**
  String get trafficTitle;

  /// No description provided for @trafficRangeSemantics.
  ///
  /// In zh, this message translates to:
  /// **'时间跨度 {preset}'**
  String trafficRangeSemantics(String preset);

  /// No description provided for @trafficAutoScaleTooltip.
  ///
  /// In zh, this message translates to:
  /// **'开启时纵轴随视口峰值自动缩放；关闭或按住 Ctrl+滚轮 可手动缩放纵轴量程'**
  String get trafficAutoScaleTooltip;

  /// No description provided for @trafficAutoScaleLabel.
  ///
  /// In zh, this message translates to:
  /// **'自动缩放'**
  String get trafficAutoScaleLabel;

  /// No description provided for @trafficExportTooltip.
  ///
  /// In zh, this message translates to:
  /// **'导出流量统计图表'**
  String get trafficExportTooltip;

  /// No description provided for @trafficExportEmptyTooltip.
  ///
  /// In zh, this message translates to:
  /// **'暂无流量数据可导出'**
  String get trafficExportEmptyTooltip;

  /// No description provided for @trafficExportHtml.
  ///
  /// In zh, this message translates to:
  /// **'交互式图表报告 (.html)'**
  String get trafficExportHtml;

  /// No description provided for @trafficExportPng.
  ///
  /// In zh, this message translates to:
  /// **'图表高清图片 (.png)'**
  String get trafficExportPng;

  /// No description provided for @trafficExportCsv.
  ///
  /// In zh, this message translates to:
  /// **'原始采样数据 (.csv)'**
  String get trafficExportCsv;

  /// No description provided for @trafficExporting.
  ///
  /// In zh, this message translates to:
  /// **'导出中…'**
  String get trafficExporting;

  /// No description provided for @trafficTotalRx.
  ///
  /// In zh, this message translates to:
  /// **'累计接收 (RX)'**
  String get trafficTotalRx;

  /// No description provided for @trafficTotalTx.
  ///
  /// In zh, this message translates to:
  /// **'累计发送 (TX)'**
  String get trafficTotalTx;

  /// No description provided for @trafficFramesCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 帧'**
  String trafficFramesCount(int count);

  /// No description provided for @trafficPeakRate.
  ///
  /// In zh, this message translates to:
  /// **'峰值速率'**
  String get trafficPeakRate;

  /// No description provided for @trafficAvgRate.
  ///
  /// In zh, this message translates to:
  /// **'平均速率'**
  String get trafficAvgRate;

  /// No description provided for @trafficAvgRateDuration.
  ///
  /// In zh, this message translates to:
  /// **'平均速率 ({sec}s)'**
  String trafficAvgRateDuration(int sec);

  /// No description provided for @trafficEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂无流量数据'**
  String get trafficEmptyTitle;

  /// No description provided for @trafficEmptyDesc.
  ///
  /// In zh, this message translates to:
  /// **'产生首笔收发数据后将自动绘制实时吞吐曲线'**
  String get trafficEmptyDesc;

  /// No description provided for @trafficToggleCurveSemantics.
  ///
  /// In zh, this message translates to:
  /// **'切换 {label} 曲线'**
  String trafficToggleCurveSemantics(String label);

  /// No description provided for @termReadOnlyTransferToast.
  ///
  /// In zh, this message translates to:
  /// **'当前有协议传输任务独占发送通道，终端暂为只读'**
  String get termReadOnlyTransferToast;

  /// No description provided for @termDisconnectedToast.
  ///
  /// In zh, this message translates to:
  /// **'通信连接未打开，请先点击连接'**
  String get termDisconnectedToast;

  /// No description provided for @termSendFailed.
  ///
  /// In zh, this message translates to:
  /// **'发送失败'**
  String get termSendFailed;

  /// No description provided for @termCopiedCharsToast.
  ///
  /// In zh, this message translates to:
  /// **'已复制 {count} 字符'**
  String termCopiedCharsToast(int count);

  /// No description provided for @termMultilinePasteTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认多行粘贴'**
  String get termMultilinePasteTitle;

  /// No description provided for @termMultilinePasteContent.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板包含换行符（共 {count} 字符），在非括号粘贴模式下可能立即执行多条命令，是否继续粘贴？'**
  String termMultilinePasteContent(int count);

  /// No description provided for @termContinuePaste.
  ///
  /// In zh, this message translates to:
  /// **'继续粘贴'**
  String get termContinuePaste;

  /// No description provided for @termExportPlainLabel.
  ///
  /// In zh, this message translates to:
  /// **'纯文本'**
  String get termExportPlainLabel;

  /// No description provided for @termExportVtLabel.
  ///
  /// In zh, this message translates to:
  /// **'ANSI/VT 日志'**
  String get termExportVtLabel;

  /// No description provided for @termExportHtmlLabel.
  ///
  /// In zh, this message translates to:
  /// **'HTML 文档'**
  String get termExportHtmlLabel;

  /// No description provided for @termExportEmptyToast.
  ///
  /// In zh, this message translates to:
  /// **'当前终端无可导出内容'**
  String get termExportEmptyToast;

  /// No description provided for @termExportedToToast.
  ///
  /// In zh, this message translates to:
  /// **'已导出至 {path}'**
  String termExportedToToast(String path);

  /// No description provided for @termInitFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'终端引擎初始化失败'**
  String get termInitFailedTitle;

  /// No description provided for @termUnknownError.
  ///
  /// In zh, this message translates to:
  /// **'未知错误'**
  String get termUnknownError;

  /// No description provided for @termSwitchToDebug.
  ///
  /// In zh, this message translates to:
  /// **'切换回调试模式'**
  String get termSwitchToDebug;

  /// No description provided for @termSearchPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'查找终端历史…'**
  String get termSearchPlaceholder;

  /// No description provided for @termSearchPrevTooltip.
  ///
  /// In zh, this message translates to:
  /// **'上一处（向历史方向）'**
  String get termSearchPrevTooltip;

  /// No description provided for @termSearchNextTooltip.
  ///
  /// In zh, this message translates to:
  /// **'下一处（向最新方向）'**
  String get termSearchNextTooltip;

  /// No description provided for @termJumpToLatestBelow.
  ///
  /// In zh, this message translates to:
  /// **'回到最新 (下方 {lines} 行)'**
  String termJumpToLatestBelow(int lines);

  /// No description provided for @termMenuCopySelection.
  ///
  /// In zh, this message translates to:
  /// **'复制选区 (Ctrl+Shift+C)'**
  String get termMenuCopySelection;

  /// No description provided for @termMenuPaste.
  ///
  /// In zh, this message translates to:
  /// **'粘贴 (Ctrl+Shift+V)'**
  String get termMenuPaste;

  /// No description provided for @termMenuOptions.
  ///
  /// In zh, this message translates to:
  /// **'终端开关'**
  String get termMenuOptions;

  /// No description provided for @termMenuLocalEcho.
  ///
  /// In zh, this message translates to:
  /// **'本地回显'**
  String get termMenuLocalEcho;

  /// No description provided for @termMenuImplicitCrOnLf.
  ///
  /// In zh, this message translates to:
  /// **'接收 LF 自动补 CR'**
  String get termMenuImplicitCrOnLf;

  /// No description provided for @termMenuForceBracketedPaste.
  ///
  /// In zh, this message translates to:
  /// **'强制开启括号粘贴 (DEC 2004)'**
  String get termMenuForceBracketedPaste;

  /// No description provided for @termMenuSemanticHighlight.
  ///
  /// In zh, this message translates to:
  /// **'语义关键词高亮'**
  String get termMenuSemanticHighlight;

  /// No description provided for @termMenuEnterEol.
  ///
  /// In zh, this message translates to:
  /// **'Enter 行尾'**
  String get termMenuEnterEol;

  /// No description provided for @termMenuColumns.
  ///
  /// In zh, this message translates to:
  /// **'终端列宽'**
  String get termMenuColumns;

  /// No description provided for @termMenuColsAuto.
  ///
  /// In zh, this message translates to:
  /// **'自适应窗口'**
  String get termMenuColsAuto;

  /// No description provided for @termMenuCols80.
  ///
  /// In zh, this message translates to:
  /// **'固定 80 列'**
  String get termMenuCols80;

  /// No description provided for @termMenuCols120.
  ///
  /// In zh, this message translates to:
  /// **'固定 120 列'**
  String get termMenuCols120;

  /// No description provided for @termMenuExportPlain.
  ///
  /// In zh, this message translates to:
  /// **'导出终端纯文本 (.txt)'**
  String get termMenuExportPlain;

  /// No description provided for @termMenuExportVt.
  ///
  /// In zh, this message translates to:
  /// **'导出终端 ANSI/VT 日志 (.log)'**
  String get termMenuExportVt;

  /// No description provided for @termMenuExportHtml.
  ///
  /// In zh, this message translates to:
  /// **'导出终端 HTML (.html)'**
  String get termMenuExportHtml;

  /// No description provided for @termMenuClearScreen.
  ///
  /// In zh, this message translates to:
  /// **'清屏（保留回滚历史）'**
  String get termMenuClearScreen;

  /// No description provided for @termMenuResetTerminal.
  ///
  /// In zh, this message translates to:
  /// **'重置终端（清空屏幕与回滚）'**
  String get termMenuResetTerminal;

  /// No description provided for @qcCopySuffix.
  ///
  /// In zh, this message translates to:
  /// **'{name} 副本'**
  String qcCopySuffix(String name);

  /// No description provided for @qcClearTitle.
  ///
  /// In zh, this message translates to:
  /// **'清空快捷指令'**
  String get qcClearTitle;

  /// No description provided for @qcClearContent.
  ///
  /// In zh, this message translates to:
  /// **'确定清空全部 {count} 条快捷指令吗？'**
  String qcClearContent(int count);

  /// No description provided for @qcSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'快捷指令配置已保存'**
  String get qcSavedToast;

  /// No description provided for @qcSaveFailedToast.
  ///
  /// In zh, this message translates to:
  /// **'保存快捷指令失败：{error}'**
  String qcSaveFailedToast(String error);

  /// No description provided for @qcActionSend.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get qcActionSend;

  /// No description provided for @qcActionCopyCount.
  ///
  /// In zh, this message translates to:
  /// **'复制 ({count} 项)'**
  String qcActionCopyCount(int count);

  /// No description provided for @qcActionDeleteCount.
  ///
  /// In zh, this message translates to:
  /// **'删除 ({count} 项)'**
  String qcActionDeleteCount(int count);

  /// No description provided for @qcNewTextCommand.
  ///
  /// In zh, this message translates to:
  /// **'文本命令…'**
  String get qcNewTextCommand;

  /// No description provided for @qcNewHexCommand.
  ///
  /// In zh, this message translates to:
  /// **'HEX 命令…'**
  String get qcNewHexCommand;

  /// No description provided for @qcNewFileCommand.
  ///
  /// In zh, this message translates to:
  /// **'文件命令…'**
  String get qcNewFileCommand;

  /// No description provided for @qcFindEllipsis.
  ///
  /// In zh, this message translates to:
  /// **'查找…'**
  String get qcFindEllipsis;

  /// No description provided for @qcSort.
  ///
  /// In zh, this message translates to:
  /// **'排序'**
  String get qcSort;

  /// No description provided for @qcSortNameAsc.
  ///
  /// In zh, this message translates to:
  /// **'按名称升序'**
  String get qcSortNameAsc;

  /// No description provided for @qcSortNameDesc.
  ///
  /// In zh, this message translates to:
  /// **'按名称降序'**
  String get qcSortNameDesc;

  /// No description provided for @qcSortByKind.
  ///
  /// In zh, this message translates to:
  /// **'按类型排序'**
  String get qcSortByKind;

  /// No description provided for @qcImportEllipsis.
  ///
  /// In zh, this message translates to:
  /// **'导入…'**
  String get qcImportEllipsis;

  /// No description provided for @qcExportEllipsis.
  ///
  /// In zh, this message translates to:
  /// **'导出…'**
  String get qcExportEllipsis;

  /// No description provided for @qcNoAvailableInterfaces.
  ///
  /// In zh, this message translates to:
  /// **'暂无可用接口（请先连接会话）'**
  String get qcNoAvailableInterfaces;

  /// No description provided for @qcAllAvailableInterfaces.
  ///
  /// In zh, this message translates to:
  /// **'全部可用接口 ({count})'**
  String qcAllAvailableInterfaces(int count);

  /// No description provided for @qcNoFileSelected.
  ///
  /// In zh, this message translates to:
  /// **'(未选择文件)'**
  String get qcNoFileSelected;

  /// No description provided for @qcBatchInfo.
  ///
  /// In zh, this message translates to:
  /// **'延迟 {delayMs}ms · 重复 {repeatCount} 次'**
  String qcBatchInfo(int delayMs, int repeatCount);

  /// No description provided for @qcProtocolDeleted.
  ///
  /// In zh, this message translates to:
  /// **'未选择协议（原协议已删除）'**
  String get qcProtocolDeleted;

  /// No description provided for @qcColKind.
  ///
  /// In zh, this message translates to:
  /// **'类型'**
  String get qcColKind;

  /// No description provided for @qcColDelay.
  ///
  /// In zh, this message translates to:
  /// **'延迟'**
  String get qcColDelay;

  /// No description provided for @qcColRepeat.
  ///
  /// In zh, this message translates to:
  /// **'重复'**
  String get qcColRepeat;

  /// No description provided for @qcColData.
  ///
  /// In zh, this message translates to:
  /// **'数据'**
  String get qcColData;

  /// No description provided for @qcFilterPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'筛选'**
  String get qcFilterPlaceholder;

  /// No description provided for @qcClearFilterSemantics.
  ///
  /// In zh, this message translates to:
  /// **'清空筛选'**
  String get qcClearFilterSemantics;

  /// No description provided for @qcDisableAllTooltip.
  ///
  /// In zh, this message translates to:
  /// **'全部取消启用'**
  String get qcDisableAllTooltip;

  /// No description provided for @qcEnableAllTooltip.
  ///
  /// In zh, this message translates to:
  /// **'全部启用'**
  String get qcEnableAllTooltip;

  /// No description provided for @qcEmptyList.
  ///
  /// In zh, this message translates to:
  /// **'暂无快捷指令'**
  String get qcEmptyList;

  /// No description provided for @qcNoMatching.
  ///
  /// In zh, this message translates to:
  /// **'无匹配指令'**
  String get qcNoMatching;

  /// No description provided for @qcCreateCommand.
  ///
  /// In zh, this message translates to:
  /// **'新建快捷指令'**
  String get qcCreateCommand;

  /// No description provided for @qcDelayCellTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送后延迟 {delayMs} ms（双击编辑）'**
  String qcDelayCellTooltip(int delayMs);

  /// No description provided for @qcRepeatCellTooltip.
  ///
  /// In zh, this message translates to:
  /// **'重复 {repeatCount} 次（双击编辑）'**
  String qcRepeatCellTooltip(int repeatCount);

  /// No description provided for @qcSelectInterfaceFirstTooltip.
  ///
  /// In zh, this message translates to:
  /// **'请先在底部选择至少一个可用接口'**
  String get qcSelectInterfaceFirstTooltip;

  /// No description provided for @qcSendNamedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送「{name}」'**
  String qcSendNamedTooltip(String name);

  /// No description provided for @qcSendFileWithProtocolTooltip.
  ///
  /// In zh, this message translates to:
  /// **'使用协议发送文件'**
  String get qcSendFileWithProtocolTooltip;

  /// No description provided for @qcSendToSelectedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送到已选接口'**
  String get qcSendToSelectedTooltip;

  /// No description provided for @qcModeSingle.
  ///
  /// In zh, this message translates to:
  /// **'单次'**
  String get qcModeSingle;

  /// No description provided for @qcModeLoop.
  ///
  /// In zh, this message translates to:
  /// **'循环'**
  String get qcModeLoop;

  /// No description provided for @qcSelectedInterfacesTooltip.
  ///
  /// In zh, this message translates to:
  /// **'已选接口：{names}'**
  String qcSelectedInterfacesTooltip(String names);

  /// No description provided for @qcSelectTargetInterfacesTooltip.
  ///
  /// In zh, this message translates to:
  /// **'点击选择发送接口（未选择时不可发送）'**
  String get qcSelectTargetInterfacesTooltip;

  /// No description provided for @qcInterfaceCount.
  ///
  /// In zh, this message translates to:
  /// **'接口 {count}'**
  String qcInterfaceCount(int count);

  /// No description provided for @qcSelectOneInterfaceTooltip.
  ///
  /// In zh, this message translates to:
  /// **'请先选择至少一个可用接口'**
  String get qcSelectOneInterfaceTooltip;

  /// No description provided for @qcStopBatchTooltip.
  ///
  /// In zh, this message translates to:
  /// **'停止批量发送'**
  String get qcStopBatchTooltip;

  /// No description provided for @qcStartBatchTooltip.
  ///
  /// In zh, this message translates to:
  /// **'启动批量发送'**
  String get qcStartBatchTooltip;

  /// No description provided for @qcStop.
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get qcStop;

  /// No description provided for @qcDelayRangeError.
  ///
  /// In zh, this message translates to:
  /// **'延迟须为 0 ~ 3600000 之间的整数'**
  String get qcDelayRangeError;

  /// No description provided for @qcRepeatRangeError.
  ///
  /// In zh, this message translates to:
  /// **'重复次数须为不小于 1 的整数'**
  String get qcRepeatRangeError;

  /// No description provided for @qcFilePathRequired.
  ///
  /// In zh, this message translates to:
  /// **'请选择或输入本地文件路径'**
  String get qcFilePathRequired;

  /// No description provided for @qcFileProtocolRequired.
  ///
  /// In zh, this message translates to:
  /// **'请从协议库中选择文件发送协议'**
  String get qcFileProtocolRequired;

  /// No description provided for @qcHexFormatInvalid.
  ///
  /// In zh, this message translates to:
  /// **'HEX 格式不合法，请输入有效的十六进制字符（0-9、A-F）'**
  String get qcHexFormatInvalid;

  /// No description provided for @qcPayloadOrEolRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入发送数据或勾选行尾'**
  String get qcPayloadOrEolRequired;

  /// No description provided for @qcKindText.
  ///
  /// In zh, this message translates to:
  /// **'文本'**
  String get qcKindText;

  /// No description provided for @qcKindFile.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get qcKindFile;

  /// No description provided for @qcEditorEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑 · {hint}'**
  String qcEditorEditTitle(String hint);

  /// No description provided for @qcEditorAddTitle.
  ///
  /// In zh, this message translates to:
  /// **'添加数据项'**
  String get qcEditorAddTitle;

  /// No description provided for @qcEditorNamePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'名称（选填，留空显示发送图标）'**
  String get qcEditorNamePlaceholder;

  /// No description provided for @qcEditorFilePathPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'本地文件路径'**
  String get qcEditorFilePathPlaceholder;

  /// No description provided for @qcEditorNoFileProtocols.
  ///
  /// In zh, this message translates to:
  /// **'协议库中暂无可用文件发送协议'**
  String get qcEditorNoFileProtocols;

  /// No description provided for @qcEditorProtocolDeleted.
  ///
  /// In zh, this message translates to:
  /// **'原协议已删除，请重新选择'**
  String get qcEditorProtocolDeleted;

  /// No description provided for @qcEditorHexPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'HEX 字节（如 42 4C 20 24）'**
  String get qcEditorHexPlaceholder;

  /// No description provided for @qcEditorTextPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'发送文本数据'**
  String get qcEditorTextPlaceholder;

  /// No description provided for @qcEditorDelayUnitTooltip.
  ///
  /// In zh, this message translates to:
  /// **'单位：ms'**
  String get qcEditorDelayUnitTooltip;

  /// No description provided for @qcJsonFileFilter.
  ///
  /// In zh, this message translates to:
  /// **'JSON 文件'**
  String get qcJsonFileFilter;

  /// No description provided for @qcImportEmptyToast.
  ///
  /// In zh, this message translates to:
  /// **'配置文件中不包含有效的快捷指令'**
  String get qcImportEmptyToast;

  /// No description provided for @qcImportTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入快捷指令'**
  String get qcImportTitle;

  /// No description provided for @qcImportContent.
  ///
  /// In zh, this message translates to:
  /// **'检测到 {count} 条快捷指令，请选择导入方式：'**
  String qcImportContent(int count);

  /// No description provided for @qcImportAppend.
  ///
  /// In zh, this message translates to:
  /// **'追加到列表'**
  String get qcImportAppend;

  /// No description provided for @qcImportReplace.
  ///
  /// In zh, this message translates to:
  /// **'覆盖当前列表'**
  String get qcImportReplace;

  /// No description provided for @qcImportedToast.
  ///
  /// In zh, this message translates to:
  /// **'已导入 {count} 条快捷指令'**
  String qcImportedToast(int count);

  /// No description provided for @qcImportFailedToast.
  ///
  /// In zh, this message translates to:
  /// **'导入失败：{error}'**
  String qcImportFailedToast(String error);

  /// No description provided for @qcExportConfirmButton.
  ///
  /// In zh, this message translates to:
  /// **'导出快捷指令配置'**
  String get qcExportConfirmButton;

  /// No description provided for @qcExportedToast.
  ///
  /// In zh, this message translates to:
  /// **'已导出 {count} 条快捷指令'**
  String qcExportedToast(int count);

  /// No description provided for @tagIconSquare.
  ///
  /// In zh, this message translates to:
  /// **'方块'**
  String get tagIconSquare;

  /// No description provided for @tagIconCircle.
  ///
  /// In zh, this message translates to:
  /// **'圆点'**
  String get tagIconCircle;

  /// No description provided for @tagIconTerminal.
  ///
  /// In zh, this message translates to:
  /// **'终端'**
  String get tagIconTerminal;

  /// No description provided for @tagIconSerial.
  ///
  /// In zh, this message translates to:
  /// **'串口'**
  String get tagIconSerial;

  /// No description provided for @tagIconChip.
  ///
  /// In zh, this message translates to:
  /// **'芯片'**
  String get tagIconChip;

  /// No description provided for @tagIconBoard.
  ///
  /// In zh, this message translates to:
  /// **'开发板'**
  String get tagIconBoard;

  /// No description provided for @tagIconNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络'**
  String get tagIconNetwork;

  /// No description provided for @tagIconLan.
  ///
  /// In zh, this message translates to:
  /// **'局域网'**
  String get tagIconLan;

  /// No description provided for @tagIconSensor.
  ///
  /// In zh, this message translates to:
  /// **'传感器'**
  String get tagIconSensor;

  /// No description provided for @tagIconPower.
  ///
  /// In zh, this message translates to:
  /// **'电源'**
  String get tagIconPower;

  /// No description provided for @tagIconDebug.
  ///
  /// In zh, this message translates to:
  /// **'调试'**
  String get tagIconDebug;

  /// No description provided for @tagIconBookmark.
  ///
  /// In zh, this message translates to:
  /// **'书签'**
  String get tagIconBookmark;

  /// No description provided for @tagFieldLabel.
  ///
  /// In zh, this message translates to:
  /// **'会话标签'**
  String get tagFieldLabel;

  /// No description provided for @tagPickIconTooltip.
  ///
  /// In zh, this message translates to:
  /// **'选择标签图标'**
  String get tagPickIconTooltip;

  /// No description provided for @tagPickColorTooltip.
  ///
  /// In zh, this message translates to:
  /// **'打开取色板'**
  String get tagPickColorTooltip;

  /// No description provided for @tagPickColorTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择标签颜色'**
  String get tagPickColorTitle;

  /// No description provided for @sendBarKindFileSend.
  ///
  /// In zh, this message translates to:
  /// **'文件发送'**
  String get sendBarKindFileSend;

  /// No description provided for @sendBarKindFileReceive.
  ///
  /// In zh, this message translates to:
  /// **'文件接收'**
  String get sendBarKindFileReceive;

  /// No description provided for @sendBarKindInteraction.
  ///
  /// In zh, this message translates to:
  /// **'协议交互'**
  String get sendBarKindInteraction;

  /// No description provided for @sendBarSelectReceiveDir.
  ///
  /// In zh, this message translates to:
  /// **'选择接收文件目录'**
  String get sendBarSelectReceiveDir;

  /// No description provided for @sendBarPhaseRunning.
  ///
  /// In zh, this message translates to:
  /// **'执行中'**
  String get sendBarPhaseRunning;

  /// No description provided for @sendBarPhaseSucceeded.
  ///
  /// In zh, this message translates to:
  /// **'已完成'**
  String get sendBarPhaseSucceeded;

  /// No description provided for @sendBarPhaseFailed.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get sendBarPhaseFailed;

  /// No description provided for @sendBarPhaseCancelled.
  ///
  /// In zh, this message translates to:
  /// **'已停止'**
  String get sendBarPhaseCancelled;

  /// No description provided for @sendBarPhaseNotExecuted.
  ///
  /// In zh, this message translates to:
  /// **'未执行'**
  String get sendBarPhaseNotExecuted;

  /// No description provided for @sendBarKindShortSend.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get sendBarKindShortSend;

  /// No description provided for @sendBarKindShortReceive.
  ///
  /// In zh, this message translates to:
  /// **'接收'**
  String get sendBarKindShortReceive;

  /// No description provided for @sendBarKindShortInteraction.
  ///
  /// In zh, this message translates to:
  /// **'交互'**
  String get sendBarKindShortInteraction;

  /// No description provided for @sendBarTransferDetailTitle.
  ///
  /// In zh, this message translates to:
  /// **'文件传输 · {protocolName}'**
  String sendBarTransferDetailTitle(String protocolName);

  /// No description provided for @sendBarDetailFile.
  ///
  /// In zh, this message translates to:
  /// **'文件：{fileName}'**
  String sendBarDetailFile(String fileName);

  /// No description provided for @sendBarLoopIntervalInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的整数毫秒'**
  String get sendBarLoopIntervalInvalid;

  /// No description provided for @sendBarSendToTitle.
  ///
  /// In zh, this message translates to:
  /// **'向 {name} 发送'**
  String sendBarSendToTitle(String name);

  /// No description provided for @sendBarHexPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入 HEX 字节（如 01 03 00 00 00 02，支持粘贴 0x01,0x03 后点格式化）'**
  String get sendBarHexPlaceholder;

  /// No description provided for @sendBarTextPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入发送内容（Enter 发送，Alt+Enter 换行）'**
  String get sendBarTextPlaceholder;

  /// No description provided for @sendBarNoLineEnding.
  ///
  /// In zh, this message translates to:
  /// **'无行尾'**
  String get sendBarNoLineEnding;

  /// No description provided for @sendBarToolsTransferTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送工具菜单（文件传输 · {kind}）'**
  String sendBarToolsTransferTooltip(String kind);

  /// No description provided for @sendBarLoopingStatus.
  ///
  /// In zh, this message translates to:
  /// **'循环中 {ms}ms'**
  String sendBarLoopingStatus(int ms);

  /// No description provided for @sendBarToolsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'发送工具菜单（{summary}）'**
  String sendBarToolsTooltip(String summary);

  /// No description provided for @sendBarMenuSendMode.
  ///
  /// In zh, this message translates to:
  /// **'发送模式 ({mode})'**
  String sendBarMenuSendMode(String mode);

  /// No description provided for @sendBarStopTransfer.
  ///
  /// In zh, this message translates to:
  /// **'停止传输'**
  String get sendBarStopTransfer;

  /// No description provided for @sendBarViewTransferDetails.
  ///
  /// In zh, this message translates to:
  /// **'查看传输详情'**
  String get sendBarViewTransferDetails;

  /// No description provided for @sendBarClearTaskStatus.
  ///
  /// In zh, this message translates to:
  /// **'清空任务状态'**
  String get sendBarClearTaskStatus;

  /// No description provided for @sendBarMenuSendFormat.
  ///
  /// In zh, this message translates to:
  /// **'发送格式 ({format})'**
  String sendBarMenuSendFormat(String format);

  /// No description provided for @sendBarFormatHex.
  ///
  /// In zh, this message translates to:
  /// **'格式化 HEX'**
  String get sendBarFormatHex;

  /// No description provided for @sendBarMenuLineEnding.
  ///
  /// In zh, this message translates to:
  /// **'行尾设置 ({label})'**
  String sendBarMenuLineEnding(String label);

  /// No description provided for @sendBarMenuChecksum.
  ///
  /// In zh, this message translates to:
  /// **'自动校验 ({label})'**
  String sendBarMenuChecksum(String label);

  /// No description provided for @sendBarBuildFrameEllipsis.
  ///
  /// In zh, this message translates to:
  /// **'协议构帧…'**
  String get sendBarBuildFrameEllipsis;

  /// No description provided for @sendBarMenuLoopRunning.
  ///
  /// In zh, this message translates to:
  /// **'循环发送 (运行中)'**
  String get sendBarMenuLoopRunning;

  /// No description provided for @sendBarMenuLoop.
  ///
  /// In zh, this message translates to:
  /// **'循环发送'**
  String get sendBarMenuLoop;

  /// No description provided for @sendBarStopLoop.
  ///
  /// In zh, this message translates to:
  /// **'停止循环发送'**
  String get sendBarStopLoop;

  /// No description provided for @sendBarStartLoop.
  ///
  /// In zh, this message translates to:
  /// **'开始循环发送'**
  String get sendBarStartLoop;

  /// No description provided for @sendBarLoopIntervalLabel.
  ///
  /// In zh, this message translates to:
  /// **'循环间隔'**
  String get sendBarLoopIntervalLabel;

  /// No description provided for @sendBarMenuHistory.
  ///
  /// In zh, this message translates to:
  /// **'发送历史'**
  String get sendBarMenuHistory;

  /// No description provided for @sendBarMenuHistoryCount.
  ///
  /// In zh, this message translates to:
  /// **'发送历史 ({count})'**
  String sendBarMenuHistoryCount(int count);

  /// No description provided for @sendBarNoHistory.
  ///
  /// In zh, this message translates to:
  /// **'暂无发送历史'**
  String get sendBarNoHistory;

  /// No description provided for @sendBarClearInput.
  ///
  /// In zh, this message translates to:
  /// **'清空输入'**
  String get sendBarClearInput;

  /// No description provided for @sendBarPickDir.
  ///
  /// In zh, this message translates to:
  /// **'选择目录'**
  String get sendBarPickDir;

  /// No description provided for @sendBarPickFile.
  ///
  /// In zh, this message translates to:
  /// **'选择文件'**
  String get sendBarPickFile;

  /// No description provided for @sendBarClearPathTooltip.
  ///
  /// In zh, this message translates to:
  /// **'清空路径'**
  String get sendBarClearPathTooltip;

  /// No description provided for @sendBarReadyZero.
  ///
  /// In zh, this message translates to:
  /// **'就绪 · 0%'**
  String get sendBarReadyZero;

  /// No description provided for @sendBarRowTransferType.
  ///
  /// In zh, this message translates to:
  /// **'传输类型'**
  String get sendBarRowTransferType;

  /// No description provided for @sendBarLogButton.
  ///
  /// In zh, this message translates to:
  /// **'日志'**
  String get sendBarLogButton;

  /// No description provided for @sendBarCollapseLogTooltip.
  ///
  /// In zh, this message translates to:
  /// **'收起协议日志'**
  String get sendBarCollapseLogTooltip;

  /// No description provided for @sendBarExpandLogTooltip.
  ///
  /// In zh, this message translates to:
  /// **'展开协议日志'**
  String get sendBarExpandLogTooltip;

  /// No description provided for @sendBarRowInteractionProtocol.
  ///
  /// In zh, this message translates to:
  /// **'交互协议'**
  String get sendBarRowInteractionProtocol;

  /// No description provided for @sendBarNoProtocolsForKind.
  ///
  /// In zh, this message translates to:
  /// **'协议库中暂无可用的「{kind}」交互协议'**
  String sendBarNoProtocolsForKind(String kind);

  /// No description provided for @sendBarRowSendFile.
  ///
  /// In zh, this message translates to:
  /// **'发送文件'**
  String get sendBarRowSendFile;

  /// No description provided for @sendBarSendFileOptionalHint.
  ///
  /// In zh, this message translates to:
  /// **'选择或输入待发送文件路径（可选）'**
  String get sendBarSendFileOptionalHint;

  /// No description provided for @sendBarSendFileHint.
  ///
  /// In zh, this message translates to:
  /// **'选择或输入待发送文件路径'**
  String get sendBarSendFileHint;

  /// No description provided for @sendBarRowReceivePath.
  ///
  /// In zh, this message translates to:
  /// **'接收路径'**
  String get sendBarRowReceivePath;

  /// No description provided for @sendBarReceivePathOptionalHint.
  ///
  /// In zh, this message translates to:
  /// **'选择或输入接收文件保存目录（可选）'**
  String get sendBarReceivePathOptionalHint;

  /// No description provided for @sendBarReceivePathHint.
  ///
  /// In zh, this message translates to:
  /// **'选择或输入接收文件保存目录'**
  String get sendBarReceivePathHint;

  /// No description provided for @sendBarRowProgress.
  ///
  /// In zh, this message translates to:
  /// **'传输进度'**
  String get sendBarRowProgress;

  /// No description provided for @sendBarClickStopLoopTooltip.
  ///
  /// In zh, this message translates to:
  /// **'点击停止循环发送'**
  String get sendBarClickStopLoopTooltip;

  /// No description provided for @sendBarTransferCollapsed.
  ///
  /// In zh, this message translates to:
  /// **'文件传输区已折叠'**
  String get sendBarTransferCollapsed;

  /// No description provided for @sendBarSendCollapsed.
  ///
  /// In zh, this message translates to:
  /// **'发送区已折叠'**
  String get sendBarSendCollapsed;

  /// No description provided for @sendBarLoopingStopBadge.
  ///
  /// In zh, this message translates to:
  /// **'循环中 {ms}ms · 停止'**
  String sendBarLoopingStopBadge(int ms);

  /// No description provided for @sendBarTransferringBytes.
  ///
  /// In zh, this message translates to:
  /// **'传输中 {bytes}'**
  String sendBarTransferringBytes(String bytes);

  /// No description provided for @sendBarTransferringPercent.
  ///
  /// In zh, this message translates to:
  /// **'传输中 {percent}%'**
  String sendBarTransferringPercent(int percent);

  /// No description provided for @sendBarExpandTooltip.
  ///
  /// In zh, this message translates to:
  /// **'展开发送区'**
  String get sendBarExpandTooltip;

  /// No description provided for @sendBarActionReceiveFile.
  ///
  /// In zh, this message translates to:
  /// **'接收文件'**
  String get sendBarActionReceiveFile;

  /// No description provided for @sendBarActionRunProtocol.
  ///
  /// In zh, this message translates to:
  /// **'执行协议'**
  String get sendBarActionRunProtocol;

  /// No description provided for @sendBarStopCurrentTransferTooltip.
  ///
  /// In zh, this message translates to:
  /// **'停止当前文件传输'**
  String get sendBarStopCurrentTransferTooltip;

  /// No description provided for @sendBarConnectFirstTooltip.
  ///
  /// In zh, this message translates to:
  /// **'请先连接接口'**
  String get sendBarConnectFirstTooltip;

  /// No description provided for @sendBarNoProtocolTooltip.
  ///
  /// In zh, this message translates to:
  /// **'协议库中暂无可用协议'**
  String get sendBarNoProtocolTooltip;

  /// No description provided for @sendBarSelectReceivePathFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先选择接收路径'**
  String get sendBarSelectReceivePathFirst;

  /// No description provided for @sendBarSelectSendFileFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先选择待发送文件'**
  String get sendBarSelectSendFileFirst;

  /// No description provided for @sendBarStartTransferTooltip.
  ///
  /// In zh, this message translates to:
  /// **'开始{action}'**
  String sendBarStartTransferTooltip(String action);

  /// No description provided for @sendBarOpenInputDialogTooltip.
  ///
  /// In zh, this message translates to:
  /// **'打开发送输入框'**
  String get sendBarOpenInputDialogTooltip;

  /// No description provided for @sendBarCollapseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'折叠发送区'**
  String get sendBarCollapseTooltip;

  /// No description provided for @sendBarBuildFrameTitle.
  ///
  /// In zh, this message translates to:
  /// **'按解析协议构帧'**
  String get sendBarBuildFrameTitle;

  /// No description provided for @sendBarParserProtocolLabel.
  ///
  /// In zh, this message translates to:
  /// **'解析协议'**
  String get sendBarParserProtocolLabel;

  /// No description provided for @sendBarMessageTypeLabel.
  ///
  /// In zh, this message translates to:
  /// **'消息类型'**
  String get sendBarMessageTypeLabel;

  /// No description provided for @sendBarBuildFrameError.
  ///
  /// In zh, this message translates to:
  /// **'构帧错误：{error}'**
  String sendBarBuildFrameError(String error);

  /// No description provided for @sendBarBuildFramePreview.
  ///
  /// In zh, this message translates to:
  /// **'预览 ({bytes}B)：{hex}'**
  String sendBarBuildFramePreview(int bytes, String hex);

  /// No description provided for @sendBarFillInputButton.
  ///
  /// In zh, this message translates to:
  /// **'填入发送框'**
  String get sendBarFillInputButton;

  /// No description provided for @sendBarDirectSendButton.
  ///
  /// In zh, this message translates to:
  /// **'直接发送'**
  String get sendBarDirectSendButton;

  /// No description provided for @commFramingRaw.
  ///
  /// In zh, this message translates to:
  /// **'原始块'**
  String get commFramingRaw;

  /// No description provided for @commFramingTimeout.
  ///
  /// In zh, this message translates to:
  /// **'超时断帧'**
  String get commFramingTimeout;

  /// No description provided for @commFramingNewline.
  ///
  /// In zh, this message translates to:
  /// **'按换行断行'**
  String get commFramingNewline;

  /// No description provided for @commFramingProtocol.
  ///
  /// In zh, this message translates to:
  /// **'协议解析'**
  String get commFramingProtocol;

  /// No description provided for @commExportJsonl.
  ///
  /// In zh, this message translates to:
  /// **'JSONL 原始记录 (.jsonl)'**
  String get commExportJsonl;

  /// No description provided for @commExportText.
  ///
  /// In zh, this message translates to:
  /// **'可读文本日志 (.txt)'**
  String get commExportText;

  /// No description provided for @commExportBinaryAll.
  ///
  /// In zh, this message translates to:
  /// **'原始二进制 (.bin 全部)'**
  String get commExportBinaryAll;

  /// No description provided for @commExportBinaryRx.
  ///
  /// In zh, this message translates to:
  /// **'原始二进制 (.bin 仅 RX)'**
  String get commExportBinaryRx;

  /// No description provided for @commSendModeData.
  ///
  /// In zh, this message translates to:
  /// **'数据发送'**
  String get commSendModeData;

  /// No description provided for @commSendModeFileTransfer.
  ///
  /// In zh, this message translates to:
  /// **'文件传输'**
  String get commSendModeFileTransfer;

  /// No description provided for @commChecksumNone.
  ///
  /// In zh, this message translates to:
  /// **'无校验'**
  String get commChecksumNone;

  /// No description provided for @qcBatchLoopOnce.
  ///
  /// In zh, this message translates to:
  /// **'单次执行'**
  String get qcBatchLoopOnce;

  /// No description provided for @qcBatchLoopInfinite.
  ///
  /// In zh, this message translates to:
  /// **'无限循环'**
  String get qcBatchLoopInfinite;

  /// No description provided for @commSearchKindRegex.
  ///
  /// In zh, this message translates to:
  /// **'正则'**
  String get commSearchKindRegex;

  /// No description provided for @commSearchDirRxOnly.
  ///
  /// In zh, this message translates to:
  /// **'仅 RX'**
  String get commSearchDirRxOnly;

  /// No description provided for @commSearchDirTxOnly.
  ///
  /// In zh, this message translates to:
  /// **'仅 TX'**
  String get commSearchDirTxOnly;

  /// No description provided for @trafficExportFilterHtml.
  ///
  /// In zh, this message translates to:
  /// **'HTML 网页'**
  String get trafficExportFilterHtml;

  /// No description provided for @trafficExportFilterPng.
  ///
  /// In zh, this message translates to:
  /// **'PNG 图片'**
  String get trafficExportFilterPng;

  /// No description provided for @trafficExportFilterCsv.
  ///
  /// In zh, this message translates to:
  /// **'CSV 表格'**
  String get trafficExportFilterCsv;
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
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
