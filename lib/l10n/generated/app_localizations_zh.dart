// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'CloveCOM';

  @override
  String get navGroupCommunication => '设备通信';

  @override
  String get navGroupTools => '开发工具';

  @override
  String get navModuleCommunication => '接口通信';

  @override
  String get navModuleCh34x => 'CH34x 调试';

  @override
  String get navModuleToolbox => '工具箱';

  @override
  String get navModuleProtocolEditor => '协议编辑';

  @override
  String get navModuleLua => 'Lua';

  @override
  String get commonOk => '确定';

  @override
  String get commonCancel => '取消';

  @override
  String get commonClose => '关闭';

  @override
  String get commonSave => '保存';

  @override
  String get commonDelete => '删除';

  @override
  String get commonClear => '清空';

  @override
  String get commonReset => '重置';

  @override
  String get commonImport => '导入';

  @override
  String get commonExport => '导出';

  @override
  String get commonRefresh => '刷新';

  @override
  String get commonCopy => '复制';

  @override
  String get commonCopied => '已复制';

  @override
  String get commonSearch => '搜索';

  @override
  String get commonRetry => '重试';

  @override
  String get commonApply => '应用';

  @override
  String get commonCreate => '新建';

  @override
  String get commonEdit => '编辑';

  @override
  String get commonBrowse => '浏览';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsTooltip => '应用设置';

  @override
  String get settingsUpdateAvailableSemantics => '有可用更新';

  @override
  String get settingsSearchPlaceholder => '搜索设置';

  @override
  String get settingsSearchClearTooltip => '清空搜索';

  @override
  String get settingsSearchResultsTitle => '搜索结果';

  @override
  String get settingsNoMatch => '未找到匹配的设置';

  @override
  String get settingsWindowRestoreTooltip => '还原设置窗口';

  @override
  String get settingsWindowMaximizeTooltip => '最大化设置窗口';

  @override
  String get settingsCloseTooltip => '关闭设置';

  @override
  String get settingsNavGeneral => '通用';

  @override
  String get settingsNavGeneralKeywords =>
      '通用 语言 界面语言 中文 英文 跟随系统 language locale english chinese general';

  @override
  String get settingsNavAppearance => '外观';

  @override
  String get settingsNavAppearanceKeywords =>
      '主题 配色 浅色 深色 系统 明暗模式 自定义 导入 导出 JSON theme appearance light dark custom';

  @override
  String get settingsNavAbout => '关于';

  @override
  String get settingsNavAboutKeywords =>
      'CloveCOM 版本 自动检查更新 间隔 下载 安装 软件更新 链接 更新日志 GitHub 项目主页 about version update changelog';

  @override
  String get settingsGeneralGroupLanguage => '语言';

  @override
  String get settingsGeneralLanguageTitle => '界面语言';

  @override
  String get settingsGeneralLanguageDetail =>
      '切换后即时生效；选择“跟随系统”时，中文系统显示简体中文，其余回退为 English';

  @override
  String get settingsLanguageSystem => '跟随系统';

  @override
  String get settingsLanguageZh => '简体中文';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get rttBackendJlinkDll => 'J-Link DLL 直连';

  @override
  String get rttBackendProbeRs => 'probe-rs 多探针';

  @override
  String get rttBackendTcpServer => '本地 RTT Server (TCP)';

  @override
  String get rttControlBlockModeAuto => '自动扫描 RAM';

  @override
  String get rttControlBlockModeRange => '指定扫描区间';

  @override
  String get rttControlBlockModeExact => '固定地址';

  @override
  String get rttControlBlockModeElf => '从 .elf 符号解析';

  @override
  String get luaCategoryInteraction => '交互协议';

  @override
  String get luaCategoryGeneral => '通用脚本';

  @override
  String get interfaceKindSerial => '串口';

  @override
  String get interfaceKindNic => '网卡';

  @override
  String get interfaceKindRtt => 'RTT 调试';

  @override
  String get udpModeUnicast => '单播';

  @override
  String get udpModeBroadcast => '广播';

  @override
  String get linkStateConnecting => '连接中';

  @override
  String get linkStateConnected => '已连接';

  @override
  String get linkStateRetrying => '重连中';

  @override
  String get linkStateDisconnected => '未连接';

  @override
  String get coreErrConnectionIdEmpty => '连接标识不能为空';

  @override
  String get coreErrConnectionNameEmpty => '连接名称不能为空';

  @override
  String get coreErrFlowControlInvalid => '流控模式无效';

  @override
  String get coreErrUdpPeerInvalid => 'UDP 固定对端必须包含有效地址和端口';

  @override
  String get coreErrSerialConfigInvalid => '串口配置无效';

  @override
  String get coreErrNetworkConfigInvalid => '网络地址或端口无效';

  @override
  String get coreErrHexParseInvalid => 'HEX 格式无效';

  @override
  String get coreErrProtocolInUse => '协议正在被运行中的任务使用，无法删除';

  @override
  String get windowCollapseNav => '收起导航';

  @override
  String get windowExpandNav => '展开导航';

  @override
  String get windowResizeNavSemantics => '调整导航栏宽度，双击复位';

  @override
  String get windowMinimize => '最小化';

  @override
  String get windowMaximize => '最大化';

  @override
  String get windowRestore => '还原';

  @override
  String get windowClose => '关闭';

  @override
  String get dialogBarrierClose => '关闭对话框';

  @override
  String get dialogNamePlaceholder => '请输入名称';

  @override
  String get themeModeSystem => '跟随系统';

  @override
  String get themeModeLight => '浅色';

  @override
  String get themeModeDark => '深色';

  @override
  String get themeGroupTitle => '主题';

  @override
  String get themeModeTitle => '明暗模式';

  @override
  String get themeModeDetail => '选择跟随系统时自动同步系统外观';

  @override
  String get themeSchemeTitle => '主题方案';

  @override
  String get themeSchemeDetail => '设置浅色、深色方案或管理自定义主题';

  @override
  String get themeCustomTag => '自定义';

  @override
  String get themeLightSection => '浅色主题';

  @override
  String get themeDarkSection => '深色主题';

  @override
  String get themeImportJson => '导入主题 JSON…';

  @override
  String get themeExportTemplate => '导出当前主题模板…';

  @override
  String get themeOpenDir => '打开主题目录';

  @override
  String get themeReloadCustom => '刷新自定义主题';

  @override
  String get themeFileGroupLabel => 'Winc 主题配置 (JSON)';

  @override
  String themeImportedWithWarnings(String name, int count) {
    return '已导入主题「$name」（$count 项字段告警）';
  }

  @override
  String themeImportedApplied(String name) {
    return '已导入并应用主题「$name」';
  }

  @override
  String themeImportFailed(String error) {
    return '导入主题失败：$error';
  }

  @override
  String themeExportedTemplate(String name) {
    return '已导出主题模板「$name」';
  }

  @override
  String themeExportFailed(String error) {
    return '导出主题模板失败：$error';
  }

  @override
  String themeOpenDirFailed(String error) {
    return '打开主题目录失败：$error';
  }

  @override
  String themeReloadedWithWarnings(int count, String first) {
    return '主题已刷新，存在 $count 项告警：$first';
  }

  @override
  String get themeReloadedSuccess => '自定义主题列表已刷新';

  @override
  String themeTooltipSummary(String name, String mode) {
    return '外观：$name（$mode）';
  }

  @override
  String aboutVersionLabel(String version) {
    return '版本 $version';
  }

  @override
  String get aboutGroupUpdates => '更新';

  @override
  String get aboutUpdatesUnsupported => '当前环境暂不支持应用更新。';

  @override
  String get aboutGroupLinks => '链接';

  @override
  String get aboutLinkChangelog => '更新日志';

  @override
  String get aboutLinkView => '查看';

  @override
  String aboutOpenLinkFailed(String url) {
    return '无法打开链接：$url';
  }

  @override
  String get updateAutoCheckTitle => '自动检查更新';

  @override
  String updateAutoCheckEnabledDetail(String interval) {
    return '启动时及每隔 $interval 检查，有新版本时在状态栏提示';
  }

  @override
  String get updateAutoCheckDisabledDetail => '已关闭自动检查，仍可手动检查更新';

  @override
  String get updateSoftwareTitle => '软件更新';

  @override
  String get updateCheckButton => '检查更新';

  @override
  String get updateCheckingButton => '正在检查…';

  @override
  String get updateDownloadButton => '下载更新';

  @override
  String get updateRestartInstallButton => '重启安装';

  @override
  String updateStatusReady(String version) {
    return '版本 $version 已通过校验，请保存工作后重启安装。';
  }

  @override
  String updateStatusRestarting(String version) {
    return '正在重启并安装版本 $version…';
  }

  @override
  String updateStatusAvailable(String version) {
    return '发现新版本 $version';
  }

  @override
  String updateStatusDownloading(String version) {
    return '正在下载版本 $version';
  }

  @override
  String get updateStatusChecking => '正在检查新版本…';

  @override
  String get updateStatusManual => '手动检查 CloveCOM 新版本';

  @override
  String get updateStatusNoRelease => '暂无可用的正式发行版。';

  @override
  String get updateStatusLatest => 'CloveCOM 已是最新版本';

  @override
  String get updateIntervalDisabled => '关闭';

  @override
  String get updateIntervalFiveMinutes => '5 分钟';

  @override
  String get updateIntervalSixHours => '6 小时';

  @override
  String get updateIntervalDay => '每天';

  @override
  String get updateIntervalWeek => '每周';

  @override
  String get updateErrNetwork => '无法连接更新服务，请检查网络后重试。';

  @override
  String get updateErrFileSystem => '无法保存更新安装包，请检查磁盘空间和权限后重试。';

  @override
  String get updateErrLauncher => '无法启动更新安装程序。';

  @override
  String get updateErrUnsupported => '当前环境不支持应用更新。';

  @override
  String get updateErrGeneric => '操作失败，请稍后重试。';

  @override
  String get updateActionDownloading => '正在下载…';

  @override
  String updateActionDownloadingPercent(int percent) {
    return '下载 $percent%';
  }

  @override
  String get updateActionRestart => '重启';

  @override
  String get updateActionRestarting => '正在重启…';

  @override
  String get updateActionUpdate => '更新';

  @override
  String get updateActionRetry => '重试更新';

  @override
  String get updateReadyTooltip => '保存工作后点击，退出应用并在后台安装新版，完成后自动重启。';

  @override
  String get updateDialogTitle => '检查更新';

  @override
  String get updateDialogIntervalTooltip => '定时检查更新间隔';

  @override
  String updateDialogCurrentVersion(String version) {
    return '当前版本：$version';
  }

  @override
  String get updateDialogChecking => '正在检查更新…';

  @override
  String get updateDialogNoRelease => '当前暂无可用的正式发行版，请稍后再试。';

  @override
  String get updateDialogLatest => '当前已是最新版本。';

  @override
  String updateDialogFoundVersion(String version) {
    return '发现新版本：$version';
  }

  @override
  String get updateDialogDownloadHint => '下载完成后可重启安装更新，请先保存工作。';

  @override
  String get updateDialogReadyHint => '安装包已下载并通过校验，等待重启。';

  @override
  String get updateDialogRecheck => '重新检查';

  @override
  String get commonSelectAll => '全选';

  @override
  String get luaDocsTitle => 'Lua 文档';

  @override
  String get luaDocsTabApi => 'API 参考';

  @override
  String get luaDocsTabGuide => '编写指南';

  @override
  String get luaDocsTabPrompts => 'AI 提示词';

  @override
  String get luaDocsCloseTooltip => '关闭面板';

  @override
  String get luaDocsLoadFailed => 'Lua 文档加载失败，请重新打开面板';

  @override
  String get luaDocsAllApi => '全部 API 参考';

  @override
  String get luaDocsAllGuide => '全部编写指南';

  @override
  String get luaDocsAllPrompts => '全部 AI 提示词';

  @override
  String get luaDocsIntroApi => 'API 约定';

  @override
  String get luaDocsIntroGuide => '使用概览';

  @override
  String get luaDocsIntroPrompts => '提示词说明';

  @override
  String get luaDocsCopyInteractionPromptTooltip => '复制交互协议 AI 提示词';

  @override
  String get luaDocsCopyGeneralPromptTooltip => '复制通用脚本 AI 提示词';

  @override
  String luaDocsCopiedPrompt(String category) {
    return '已复制$category AI 提示词';
  }

  @override
  String get luaDocsTransparencyLabel => '透明度';

  @override
  String get luaDocsTransparencyTooltip => '拖动或滚轮调节面板透明度，点击“透明度”归零';

  @override
  String get editorCollapseReplace => '收起替换';

  @override
  String get editorExpandReplace => '展开替换';

  @override
  String get editorFindPlaceholder => '查找…';

  @override
  String get editorCaseSensitive => '区分大小写';

  @override
  String get editorRegex => '正则表达式';

  @override
  String get editorPrevMatch => '上一处';

  @override
  String get editorNextMatch => '下一处';

  @override
  String get editorCloseFind => '关闭查找 (Esc)';

  @override
  String get editorReplacePlaceholder => '替换为…';

  @override
  String get editorReplace => '替换';

  @override
  String get editorReplaceAll => '全部替换';

  @override
  String get luaTemplateGeneral => '通用脚本';

  @override
  String get luaTemplateInteractionControl => '交互协议 · 普通交互';

  @override
  String get luaTemplateInteractionFileSend => '交互协议 · 文件发送';

  @override
  String get luaTemplateInteractionFileReceive => '交互协议 · 文件接收';

  @override
  String get luaFileFilterLabel => 'Lua 脚本';

  @override
  String luaStatusSummary(int interactions, int generals, String suffix) {
    return 'Lua 脚本：$interactions 个交互协议 · $generals 个通用脚本$suffix';
  }

  @override
  String get luaToastInteractionSaved => '交互协议已保存';

  @override
  String get luaToastGeneralSaved => '通用脚本已保存';

  @override
  String get luaToastValidationStale => '本次校验已失效，请查看当前脚本的校验状态';

  @override
  String get luaToastValidationPassed => '校验通过：Lua 语法与脚本头部配置检查通过';

  @override
  String luaToastValidationFailed(int count) {
    return '校验未通过：发现 $count 项问题，详见下方诊断';
  }

  @override
  String luaToastValidationError(String error) {
    return '无法校验脚本：$error';
  }

  @override
  String get luaToastImportedInteraction => '已识别为交互协议并导入草稿';

  @override
  String get luaToastImportedGeneral => '已导入为通用脚本草稿';

  @override
  String get luaToastExported => '脚本导出成功';

  @override
  String get luaDefaultGeneralName => '新建通用脚本';

  @override
  String get luaDefaultControlName => '新建普通交互';

  @override
  String get luaDefaultFileSendName => '新建文件发送';

  @override
  String get luaDefaultFileReceiveName => '新建文件接收';

  @override
  String get luaRenameInteractionTitle => '交互协议名称';

  @override
  String get luaRenameGeneralTitle => '通用脚本名称';

  @override
  String get luaDeleteInteractionTitle => '删除交互协议';

  @override
  String luaDeleteInteractionConfirm(String name) {
    return '交互协议「$name」正在被引用，删除后引用方将同步清空绑定并提示重新选择，是否继续删除？';
  }

  @override
  String get luaDeleteConfirmButton => '删除';

  @override
  String get luaNewScript => '新建脚本';

  @override
  String get luaImportScript => '导入脚本';

  @override
  String get luaImportScriptTooltip => '导入 .lua（自动按头部归类）';

  @override
  String get luaExportScript => '导出脚本';

  @override
  String get luaExportScriptTooltip => '导出当前脚本';

  @override
  String get luaEmptyInteractions => '暂无交互协议';

  @override
  String get luaEmptyGenerals => '暂无通用脚本';

  @override
  String get luaStateValidating => '校验中';

  @override
  String get luaStateRunnable => '可运行';

  @override
  String get luaStatePendingValidation => '待校验 / 不可运行';

  @override
  String get luaStateReferencedSuffix => ' · 已引用';

  @override
  String get luaStateRunning => '运行中';

  @override
  String luaStateSyntaxError(int count) {
    return '语法错误 ($count)';
  }

  @override
  String get luaRenameTooltip => '重命名';

  @override
  String get luaEmptyWorkspaceTitle => '请选择或新建 Lua 脚本';

  @override
  String get luaEmptyWorkspaceDesc => '在左侧选择交互协议或通用脚本开始编辑';

  @override
  String get luaRun => '运行';

  @override
  String get luaStop => '停止';

  @override
  String get luaRunTooltip => '直接运行当前草稿 (F5)';

  @override
  String get luaStopTooltip => '停止运行';

  @override
  String get luaValidate => '校验';

  @override
  String get luaValidating => '校验中…';

  @override
  String get luaUndoTooltip => '撤销 (Ctrl+Z)';

  @override
  String get luaRedoTooltip => '重做 (Ctrl+Y)';

  @override
  String get luaFindReplaceTooltip => '查找与替换 (Ctrl+F)';

  @override
  String luaTabOutput(int count) {
    return '输出 ($count)';
  }

  @override
  String luaTabDiagnostics(int count) {
    return '诊断 ($count)';
  }

  @override
  String get luaCopyOutputTooltip => '复制输出';

  @override
  String get luaCopiedOutputToast => '已复制控制台输出';

  @override
  String get luaClearOutputTooltip => '清空输出';

  @override
  String get luaExpandPanelTooltip => '展开面板';

  @override
  String get luaCollapsePanelTooltip => '收起面板';

  @override
  String get luaOutputEmptyHint => '点击上方「运行」(F5) 执行当前通用脚本，输出将显示在此处';

  @override
  String get luaDiagnosticsEmptyHint => '未发现语法或配置问题';

  @override
  String protocolStatusSummary(int count) {
    return '协议库：$count 个解析协议';
  }

  @override
  String get protocolDeleteTitle => '删除解析协议';

  @override
  String protocolDeleteReferencedConfirm(String name) {
    return '解析协议「$name」正在被通信会话引用，删除后相关会话将自动恢复默认显示，是否继续删除？';
  }

  @override
  String get protocolJsonFilter => '协议 JSON';

  @override
  String get protocolImportSuccess => '协议已导入为新草稿，请保存后生效';

  @override
  String protocolImportFailed(String error) {
    return '导入协议失败：$error';
  }

  @override
  String get protocolExportSuccess => '协议导出成功';

  @override
  String protocolExportFailed(String error) {
    return '导出协议失败：$error';
  }

  @override
  String get protocolEmptyTitle => '暂无协议';

  @override
  String get protocolEmptyDesc => '点击左侧新建或导入解析协议';

  @override
  String get protocolListTitle => '协议列表';

  @override
  String get protocolNewButton => '新建协议';

  @override
  String get protocolImportButton => '导入协议';

  @override
  String get protocolExportButton => '导出协议';

  @override
  String get protocolTreeEmptyDesc => '点击上方「新建协议」或「导入协议」开始编辑';

  @override
  String get protocolNameRequired => '请输入协议名称';

  @override
  String get protocolRenameTitle => '重命名协议';

  @override
  String get protocolCollapseMessages => '折叠消息列表';

  @override
  String get protocolExpandMessages => '展开消息列表';

  @override
  String get protocolTagReferenced => '已引用';

  @override
  String get protocolNoMessageTitle => '暂无消息类型';

  @override
  String get protocolNoMessageDesc => '请点击上方「新增消息」后编辑协议字段结构';

  @override
  String get protocolTabFrameStructure => '帧结构';

  @override
  String get protocolTabBinaryPreview => '二进制预览';

  @override
  String protocolMessageTypeLabel(String name) {
    return '消息类型：$name';
  }

  @override
  String get protocolAddMessage => '新增消息';

  @override
  String get protocolCopyMessage => '复制消息';

  @override
  String get protocolRenameMessageTitle => '重命名消息类型';

  @override
  String get protocolMessageNameRequired => '请输入消息类型名称';

  @override
  String get protocolDeleteMessageTitle => '删除消息类型';

  @override
  String protocolDeleteMessageConfirm(String name) {
    return '确认删除「$name」？此修改将在保存整份协议后生效。';
  }

  @override
  String get protocolStatusUnsaved => '未保存';

  @override
  String get protocolStatusSaved => '已保存';

  @override
  String get protocolDuplicateButton => '复制为副本';

  @override
  String protocolDuplicateSuffix(String name) {
    return '$name 副本';
  }

  @override
  String get protocolDiscardChanges => '丢弃修改';

  @override
  String get protocolSaving => '保存中…';

  @override
  String get protocolSaveButton => '保存协议';

  @override
  String get protocolTestParse => '测试解析';

  @override
  String get protocolParseSucceeded => '解析成功';

  @override
  String get protocolParseFailed => '解析失败';

  @override
  String get protocolTestAllMessages => '整份协议混合测试';

  @override
  String get protocolTestSelectedMessage => '所选消息类型测试';

  @override
  String get protocolHexTestTitle => 'HEX 测试';

  @override
  String get protocolGenerateSample => '生成样例';

  @override
  String get protocolSampleFrameLabel => '样例帧：';

  @override
  String protocolParseResultSuccess(int count) {
    return '解析结果：成功（$count 帧）';
  }

  @override
  String protocolParseResultFailed(int count) {
    return '解析结果：失败（$count 错误）';
  }

  @override
  String protocolFrameSummary(int index, String type, int bytes) {
    return '第 $index 帧 · $type · $bytes 字节';
  }

  @override
  String get protocolAllFixedLength => '全部定长';

  @override
  String protocolFieldOffsetDetail(
    String name,
    int offset,
    int size,
    String value,
  ) {
    return '$name：偏移 $offset，长度 $size B，值 $value';
  }

  @override
  String get protocolFieldLibraryTitle => '字段库';

  @override
  String get protocolFieldLibraryHint => '点击字段添加到当前消息';

  @override
  String get protocolFieldLibraryExpand => '展开字段库';

  @override
  String get protocolFieldLibraryCollapse => '折叠字段库';

  @override
  String get protocolFieldGroupBasic => '基础类型';

  @override
  String get protocolFieldGroupProtocol => '协议字段';

  @override
  String protocolFieldAddFailed(String error) {
    return '字段添加失败：$error';
  }

  @override
  String get protocolRoleHeader => '帧头';

  @override
  String get protocolRoleFrameId => '帧标识';

  @override
  String get protocolRoleLength => '长度';

  @override
  String get protocolRoleData => '数据';

  @override
  String get protocolRoleChecksum => '校验';

  @override
  String get protocolRoleTail => '帧尾';

  @override
  String get protocolRoleSkip => '跳过';

  @override
  String get protocolTypeUint => '无符号整数';

  @override
  String get protocolTypeSint => '有符号整数';

  @override
  String get protocolTypeFloat => '浮点数';

  @override
  String get protocolTypeBytes => '字节数据';

  @override
  String protocolFieldAttrHeader(String label) {
    return '$label 字段属性';
  }

  @override
  String protocolFieldDefaultName(String name) {
    return '默认名称：$name';
  }

  @override
  String protocolFieldRoleValue(String role) {
    return '角色：$role';
  }

  @override
  String protocolFieldDataTypeValue(String type) {
    return '数据类型：$type';
  }

  @override
  String protocolFieldSizeValue(int size) {
    return '长度：$size 字节';
  }

  @override
  String protocolFieldEndianValue(String endian) {
    return '字节序：$endian';
  }

  @override
  String get protocolEndianLittle => '小端';

  @override
  String get protocolEndianBig => '大端';

  @override
  String protocolFieldScaleBiasValue(String scale, String bias) {
    return '缩放：$scale，偏移：$bias';
  }

  @override
  String protocolFieldFixedBytesValue(String hex) {
    return '固定字节：$hex';
  }

  @override
  String protocolFieldPositionValue(String mode) {
    return '定位方式：$mode';
  }

  @override
  String get protocolPositionFromEnd => '从帧末尾定位';

  @override
  String get protocolPositionSequential => '按字段顺序定位';

  @override
  String protocolFieldSemanticValue(String semantic) {
    return '领域映射：$semantic';
  }

  @override
  String get protocolSelectFieldHint => '选择字段查看属性';

  @override
  String get protocolFieldPropertiesTitle => '字段属性';

  @override
  String get protocolByteOffsetPending => '待完善';

  @override
  String protocolByteOffsetValue(String offset) {
    return '字节偏移：$offset';
  }

  @override
  String get protocolFieldNameLabel => '字段名称';

  @override
  String get protocolDataTypeLabel => '数据类型';

  @override
  String get protocolFieldRoleLabel => '字段角色';

  @override
  String get protocolLengthBytesLabel => '长度（字节）';

  @override
  String protocolAutoLengthValue(String formula) {
    return '自动长度：$formula';
  }

  @override
  String get protocolSampleValueLabel => '样例值';

  @override
  String get protocolFixedBytesHexLabel => '固定字节 (HEX)';

  @override
  String get protocolEndianLabel => '字节序';

  @override
  String get protocolScaleLabel => '缩放';

  @override
  String get protocolBiasLabel => '偏移量';

  @override
  String get protocolDescriptionLabel => '描述';

  @override
  String get protocolCoverageNoAuto => '无需自动计算（全部定长）';

  @override
  String get protocolCoverageTitle => '长度覆盖范围';

  @override
  String get protocolCoverageStart => '覆盖起始字段';

  @override
  String get protocolCoverageEnd => '覆盖结束字段';

  @override
  String get protocolCoverageAutoField => '自动长度字段（bytes，可选）';

  @override
  String get protocolCoverageHint =>
      '全部定长时无需自动计算；选择一个变长数据段后，其类型设为 bytes，长度由 Length 减去范围内其余字段长度得到。样例值填写 HEX 字节。';

  @override
  String get protocolCoverageRemove => '移除覆盖规则';

  @override
  String get protocolSettingsTitle => '协议设置';

  @override
  String get protocolFrameTypeLabel => '帧类型';

  @override
  String get protocolFrameTypeFixed => '固定长度';

  @override
  String get protocolFrameTypeLength => '长度字段';

  @override
  String get protocolFrameTypeTail => '帧尾定界';

  @override
  String get protocolFrameTypeCoverage => '按长度覆盖范围确定帧长';

  @override
  String get protocolLengthFieldLabel => '长度字段';

  @override
  String get protocolLengthMultiplierLabel => '长度乘数';

  @override
  String get protocolLengthAdjustmentLabel => '长度调整';

  @override
  String get protocolCoverageConfigHint => '选中 length 字段配置各自的覆盖范围；其他字段保持固定长度。';

  @override
  String protocolRemoveCoverageTooltip(String field) {
    return '移除 $field 覆盖规则';
  }

  @override
  String get protocolMaxFrameLengthLabel => '最大帧长（字节）';

  @override
  String get protocolChecksumRuleLabel => '校验规则';

  @override
  String get protocolChecksumNone => '无';

  @override
  String get protocolStructureEmptyTitle => '从左侧字段库点击添加字段';

  @override
  String protocolStructureHeader(int count) {
    return '字段结构（$count）';
  }

  @override
  String get protocolAddFieldButton => '添加字段';

  @override
  String get protocolDragReorderTooltip => '拖拽调整字段顺序';

  @override
  String get protocolMoveUpTooltip => '上移';

  @override
  String get protocolMoveDownTooltip => '下移';

  @override
  String get toolboxToolBinLink => 'BIN 拼接';

  @override
  String get toolboxToolCrc => 'CRC 计算';

  @override
  String get toolboxFilePoolTitle => '文件列表';

  @override
  String toolboxFilePoolCount(int count) {
    return '文件列表 ($count)';
  }

  @override
  String get toolboxFilePoolOpenTooltip => '打开悬浮文件列表';

  @override
  String get toolboxFilePoolCloseTooltip => '收起悬浮文件列表';

  @override
  String get toolboxFilePoolCollapseTooltip => '收起文件列表';

  @override
  String get toolboxFilePoolAddTooltip => '添加文件到列表';

  @override
  String get toolboxFilePoolClearTooltip => '清空文件列表';

  @override
  String toolboxFilePoolHint(String tool) {
    return '双击载入当前页：$tool';
  }

  @override
  String get toolboxFilePoolFilterPlaceholder => '筛选文件名或路径…';

  @override
  String get toolboxFilePoolEmpty => '拖入任意文件到此页，或点击右上角 + 添加';

  @override
  String get toolboxFilePoolNoMatch => '无匹配文件';

  @override
  String toolboxFilePoolDropBanner(String tool) {
    return '松开以收入文件列表并载入「$tool」';
  }

  @override
  String get toolboxFilePoolIsolationHint => '各工具工作区彼此隔离，可在右侧文件列表中双击复用';

  @override
  String toolboxFilePoolPartialUnsupported(int count, String tool) {
    return '已收入右侧文件列表；另有 $count 个文件不适用于「$tool」';
  }

  @override
  String toolboxFilePoolAllUnsupported(String tool) {
    return '已收入右侧文件列表；「$tool」不支持所拖入的文件格式';
  }

  @override
  String toolboxFileEntryUnsupported(String name, String tool) {
    return '「$name」不适用于「$tool」';
  }

  @override
  String toolboxFileEntryLoadTooltip(String path, String tool) {
    return '$path\n双击载入「$tool」';
  }

  @override
  String toolboxFileEntryUnsupportedTooltip(String path, String tool) {
    return '$path\n当前页「$tool」不支持此扩展名';
  }

  @override
  String toolboxFileEntryNotApplicable(String size) {
    return '$size · 不适用';
  }

  @override
  String toolboxFileEntryLoadAction(String tool) {
    return '载入到「$tool」';
  }

  @override
  String get toolboxFileEntryRemoveTooltip => '从列表移除';

  @override
  String get toolboxTabCloseTooltip => '关闭标签';

  @override
  String get toolboxErrorCloseTooltip => '关闭错误提示';

  @override
  String get toolboxDropChooseFile => '选择文件';

  @override
  String get toolboxDropSupportedFiles => '支持的文件';

  @override
  String get toolboxDropIgnoredUnsupported => '包含不支持的文件类型，已忽略';

  @override
  String get toolboxHexViewerEmpty => '拖入或导入文件后显示 HEX/ASCII 数据';

  @override
  String binLinkStatusOverlap(int count, String used) {
    return '$count 个段 | $used | 检测到重叠';
  }

  @override
  String binLinkStatusNormal(int count, String used) {
    return '$count 个段 | $used';
  }

  @override
  String binLinkStatusPaddingSuffix(String padding) {
    return ' | 填充 $padding';
  }

  @override
  String get binLinkStatusReady => '就绪 — 拖入或打开 BIN 文件';

  @override
  String get binLinkCustomFillTitle => '自定义填充值';

  @override
  String get binLinkCustomFillPlaceholder => '输入单字节 HEX 值，如 FF';

  @override
  String get binLinkFileFilter => 'BIN 文件';

  @override
  String binLinkOverwriteTag(String name) {
    return '$name [覆盖]';
  }

  @override
  String binLinkPaddingLabel(String amount) {
    return '填充 $amount';
  }

  @override
  String binLinkPaddingHexLabel(int count, String hex) {
    return '填充 $count B ($hex)';
  }

  @override
  String binLinkMinimapJump(String label) {
    return '跳转至 $label';
  }

  @override
  String get binLinkDropHint => '拖放 BIN 文件到此处导入';

  @override
  String get binLinkImportBin => '导入 BIN';

  @override
  String get binLinkAddSegment => '新增数据段';

  @override
  String get binLinkAutoArrange => '自动排列';

  @override
  String get binLinkCheckConflict => '检查冲突';

  @override
  String get binLinkExportBin => '导出 BIN';

  @override
  String get binLinkFillPrefix => '填充：';

  @override
  String get binLinkActionsTooltip => '操作';

  @override
  String get binLinkCustomFillOption => '自定义…';

  @override
  String get binLinkStateError => '错误';

  @override
  String get binLinkStateReady => '就绪';

  @override
  String binLinkStatusSegments(int enabled, int total) {
    return '分段：$enabled/$total';
  }

  @override
  String binLinkStatusUsed(String used) {
    return '已用：$used';
  }

  @override
  String binLinkStatusPadding(String padding) {
    return '填充：$padding';
  }

  @override
  String get binLinkConflictDetected => '检测到重叠';

  @override
  String get binLinkNoConflict => '无冲突';

  @override
  String get binLinkNoEnabledSegments => '暂无启用的分段';

  @override
  String get binLinkEmptyListTitle => '尚未添加片段';

  @override
  String get binLinkEmptyListDesc => '点击顶部「导入 BIN」或拖入文件';

  @override
  String get binLinkAlignNone => '无';

  @override
  String get binLinkTagSize => '大小';

  @override
  String get binLinkTagFill => '填充';

  @override
  String binLinkOverlapWith(String name) {
    return '与 $name 重叠';
  }

  @override
  String get binLinkHexInputPlaceholder => '输入 HEX 数据，如：48 65 6C 6C 6F';

  @override
  String get binLinkToggleDisable => '点击禁用';

  @override
  String get binLinkToggleEnable => '点击启用';

  @override
  String get binLinkAddressLabel => '地址';

  @override
  String get binLinkAddressLockedTooltip => '已锁定地址（点击解锁）';

  @override
  String get binLinkAddressUnlockTooltip => '锁定地址（自动排列/拖拽排序时保持不变）';

  @override
  String get binLinkAlignLabel => '对齐';

  @override
  String get binLinkAlignDisabledPlaceholder => '不对齐';

  @override
  String get binLinkAlignPlaceholder => '无 / 4K';

  @override
  String get binLinkAlignOverwriteTooltip => '覆盖模式不参与对齐填充';

  @override
  String get binLinkAlignSelectTooltip => '选择对齐挡位（亦支持直接输入，如 4K / 0x1000）';

  @override
  String get binLinkDeleteSegmentTooltip => '删除片段';

  @override
  String get binLinkModeOverwriteTooltip => '当前：覆盖模式（允许与已有片段重合，点击切换为插入）';

  @override
  String get binLinkModeInsertTooltip => '当前：插入模式（独立占用地址，点击切换为覆盖）';

  @override
  String get binLinkModeOverwrite => '覆盖';

  @override
  String get binLinkModeInsert => '插入';

  @override
  String get crcStatusReady => '就绪 — 拖入或打开文件';

  @override
  String get crcStatusNoSelection => '未选中文件';

  @override
  String crcFilePreview(int selected, int total, String size) {
    return '文件预览：$selected / $total 个文件 · $size';
  }

  @override
  String get crcDataInputTitle => '数据输入';

  @override
  String get crcInputModeFile => '文件';

  @override
  String get crcHexPlaceholder => '例如：31 32 33 34';

  @override
  String get crcAsciiPlaceholder => '例如：hello world';

  @override
  String get crcImportFilesTitle => '导入文件';

  @override
  String get crcImportFilesSubtitle => '拖入或点击选择文件，计算 CRC（支持多选）';

  @override
  String get crcParamsTitle => 'CRC 参数';

  @override
  String get crcPresetModel => '预设模型';

  @override
  String get crcCustomModel => '自定义';

  @override
  String get crcParamWidth => '宽度 WIDTH';

  @override
  String get crcParamPoly => '多项式 POLY (HEX)';

  @override
  String get crcParamInit => '初始值 INIT (HEX)';

  @override
  String get crcParamXorOut => '结果异或值 XOROUT (HEX)';

  @override
  String get crcParamRefIn => '输入数据反转 REFIN';

  @override
  String get crcParamRefOut => '输出数据反转 REFOUT';

  @override
  String get crcPresetListTooltip => '查看 CRC 参数模型列表';

  @override
  String get crcPresetListTitle => 'CRC 参数模型列表';

  @override
  String get crcDocTitle => 'CRC 参数说明';

  @override
  String get crcDocIntro =>
      'CRC（循环冗余校验，Cyclic Redundancy Check）是数据通信中最常用的检错校验算法，支持任意长度的数据域与校验位宽。发送端对数据执行多项式除法并将余数附加到帧尾，接收端按相同参数复算比对，以验证传输完整性。';

  @override
  String get crcDocModelHeading => '参数模型定义：';

  @override
  String get crcDocName => 'NAME：参数模型名称。';

  @override
  String get crcDocWidth => 'WIDTH：校验位宽（CRC 比特数）。';

  @override
  String get crcDocPoly =>
      'POLY：生成多项式简写（HEX 表示）。例如 CRC-32 为 0x04C11DB7，省略最高位“1”，完整生成多项式为 0x104C11DB7。';

  @override
  String get crcDocInit => 'INIT：算法开始时 CRC 寄存器的初始值（HEX 表示）。';

  @override
  String get crcDocRefIn => 'REFIN：输入数据的每个字节是否按位反转（True / False）。';

  @override
  String get crcDocRefOut => 'REFOUT：计算完成后、异或输出前，结果是否按位反转（True / False）。';

  @override
  String get crcDocXorOut => 'XOROUT：计算结果与此值异或后得到最终 CRC 值。';

  @override
  String get crcTableColName => '名称';

  @override
  String get crcTableColWidth => '宽度';

  @override
  String get crcTableColPoly => '多项式 (POLY)';

  @override
  String get crcTableColInit => '初始值 (INIT)';

  @override
  String get crcTableColXorOut => '异或值 (XOROUT)';

  @override
  String get crcTableColRefIn => '输入反转';

  @override
  String get crcTableColRefOut => '输出反转';

  @override
  String get crcPolyPlaceholder => '例如：8005';

  @override
  String get crcInitPlaceholder => '例如：FFFF';

  @override
  String get crcXorOutPlaceholder => '例如：0000';

  @override
  String get crcResultTitle => '计算结果';

  @override
  String get crcCalculating => '正在计算 CRC…';

  @override
  String get crcInputPrompt => '请输入数据';

  @override
  String get crcCannotCalculate => '无法计算（请检查输入）';

  @override
  String crcByteLength(int count) {
    return '字节长度：$count 字节';
  }

  @override
  String get crcRemoveFileTooltip => '移除';

  @override
  String hxeStatusFiles(int count, String name, String size, String unsaved) {
    return '$count 个文件 · $name · $size$unsaved';
  }

  @override
  String get hxeStatusUnsavedSuffix => ' · 未保存';

  @override
  String get hxeStatusReady => '就绪 — 拖入 HEX/BIN 文件或在右侧文件列表中双击载入';

  @override
  String hxeCopiedOffset(String offset) {
    return '已复制当前位置：0x$offset';
  }

  @override
  String get hxeClipboardEmpty => '剪贴板为空，无法粘贴';

  @override
  String get hxeNoFiles => '请先导入 HEX/BIN 文件';

  @override
  String get hxeExportBusy => '正在导出文件，请稍后再试';

  @override
  String get hxeChooseFolder => '选择批量导出目录';

  @override
  String get hxeExistingFiles => '以下文件已存在';

  @override
  String get hxeOverwriteAll => '全部覆盖';

  @override
  String get hxeSkipExisting => '跳过已有文件';

  @override
  String get hxeExportReport => '导出结果';

  @override
  String hxeExportCounts(int saved, int failed, int skipped) {
    return '成功 $saved 份，失败 $failed 份，跳过 $skipped 份';
  }

  @override
  String get hxePreflightFailed => '导出预检未通过，未写入任何文件';

  @override
  String get hxeTargetCollision => '多份文档指向同一个目标文件';

  @override
  String get hxeDestinationChanged => '确认后目标文件已变化，未覆盖';

  @override
  String get hxeUnifiedAddress => '统一指定起始地址';

  @override
  String get hxeOriginalBases => '默认沿用各文件原始基址，BIN 文件从 0 开始。';

  @override
  String get hxeInvalidAddress => '请输入有效的起始地址，导出范围不得超过 0xFFFFFFFF。';

  @override
  String get hxeExportHexTitle => '导出 HEX - 起始地址';

  @override
  String get hxeBatchExportHexTitle => '批量导出 HEX - 起始地址';

  @override
  String get hxeExportHexDesc => '设置 HEX 文件的起始地址（偏移量）';

  @override
  String get hxeSkipAddressHoles => '跳过地址空洞';

  @override
  String get hxeAddressHoleLegend => '地址空洞';

  @override
  String get hxeAddressHoleTooltip =>
      '空洞中的 FF 仅用于占位。文件原有的 FF 属于有效数据，和其他字节显示一致。';

  @override
  String get hxeSkipAddressHolesHint =>
      '默认用 FF 填满地址空洞。勾选后跳过所有空洞（含首尾），保留全部有效数据，包括原有的 FF。';

  @override
  String get hxeNoAddressHolesHint => '当前文件没有地址空洞。所有字节（包括 FF）都是有效数据，导出时会保留。';

  @override
  String get hxeBinNoAddressHolesHint =>
      'BIN 文件的地址连续，没有可跳过的空洞。导出时会保留所有字节，包括 FF。';

  @override
  String get hxeBatchNoAddressHolesHint => '本次导出的文件都没有地址空洞。导出时会保留所有字节，包括 FF。';

  @override
  String get hxeStartAddressLabel => '起始地址';

  @override
  String get hxeStartAddressPlaceholder => '支持十六进制 (0x…) 或十进制';

  @override
  String hxeTabTooltip(String path, String size, String unsaved) {
    return '$path\n$size$unsaved';
  }

  @override
  String get hxeUnsavedChangesSuffix => ' · 未保存修改';

  @override
  String get binMenuUndo => '撤销';

  @override
  String get binMenuCut => '剪切';

  @override
  String get binMenuCopy => '复制';

  @override
  String get binMenuPasteInsert => '插入式粘贴';

  @override
  String get binMenuPasteOverwrite => '覆盖式粘贴';

  @override
  String get binMenuDelete => '删除';

  @override
  String get binMenuFillSelection => '填充选区…';

  @override
  String get binMenuSelectRange => '选择范围…';

  @override
  String get binMenuSelectAll => '全选';

  @override
  String get binMenuCopyOffset => '复制当前位置';

  @override
  String get binMenuExportBin => '导出 BIN';

  @override
  String get binMenuExportHex => '导出 HEX…';

  @override
  String get binMenuBatchExportBin => '批量导出 BIN';

  @override
  String get binMenuBatchExportHex => '批量导出 HEX…';

  @override
  String binFillErrRandomRange(int pass) {
    return '第 $pass 次随机字节范围必须为整数（0 - 255）';
  }

  @override
  String binFillDialogTitle(int bytes) {
    return '填充选区（$bytes B）';
  }

  @override
  String get binFillPassesTitle => '次数';

  @override
  String binFillPassLabel(int index) {
    return '第 $index 次';
  }

  @override
  String get binFillAdd => '添加';

  @override
  String get binFillOverwriteContent => '覆写内容';

  @override
  String get binFillHexLabel => 'HEX 值：';

  @override
  String get binFillHexPlaceholder => '如 00 或 DE AD';

  @override
  String get binFillRandomLabel => '随机字节：';

  @override
  String get binFillRangeDecimal => '范围（十进制）：';

  @override
  String get binFillPresetsTitle => '预置覆写方法';

  @override
  String get binFillPresetZero => '写入零字节';

  @override
  String get binFillPresetDod => '国防部标准 (DoD)';

  @override
  String get binRangeErrEmpty => '当前数据为空，无法选择范围';

  @override
  String get binRangeErrStartInvalid => '起始位置格式无效';

  @override
  String get binRangeErrEndBeforeStart => '终止位置必须大于等于起始位置';

  @override
  String get binRangeErrLengthPositive => '长度必须大于 0';

  @override
  String binRangeErrOutOfBounds(String maxOffset) {
    return '范围超出数据边界（有效偏移 0 - $maxOffset）';
  }

  @override
  String get binRangeDialogTitle => '选择范围';

  @override
  String get binRangeStartLabel => '起始位置：';

  @override
  String get binRangeEndLabel => '终止位置：';

  @override
  String get binRangeLengthLabel => '长度：';

  @override
  String get binRangeRadixHex => '十六进制';

  @override
  String get binRangeRadixDec => '十进制';

  @override
  String get binRangeRadixOct => '八进制';

  @override
  String get ch34xDropHint => '松开以加载寄存器映射';

  @override
  String get ch34xDropFormatHint => '支持 .xlsx 格式';

  @override
  String get ch34xDriverNotLoaded => 'CH341 驱动未加载';

  @override
  String ch34xConnectedDevice(String device) {
    return '已连接 $device';
  }

  @override
  String ch34xReadyWithDevices(int count) {
    return '就绪 — $count 个设备可用';
  }

  @override
  String get ch34xReadyNoDevice => '就绪 — 未检测到设备';

  @override
  String get ch34xTabRegister => '寄存器';

  @override
  String get ch34xTabNewRegister => '新建寄存器';

  @override
  String get ch34xTabTransform => '总线读写';

  @override
  String get ch34xInfoInterface => '接口';

  @override
  String get ch34xInfoDeviceAddr => '设备地址';

  @override
  String get ch34xInfoSpeed => '速率';

  @override
  String get ch34xInfoBaseAddr => '基地址';

  @override
  String get ch34xInfoByteOrder => '字节序';

  @override
  String get ch34xInfoRegCount => '寄存器数';

  @override
  String ch34xRegCountValue(int count) {
    return '$count 个';
  }

  @override
  String get ch34xNoDeviceDetected => '未检测到 CH341 设备';

  @override
  String get ch34xRefreshDevicesTooltip => '刷新设备列表';

  @override
  String get ch34xI2cSpeedPlaceholder => 'I2C 速率';

  @override
  String get ch34xDisconnect => '断开';

  @override
  String get ch34xConnecting => '连接中…';

  @override
  String get ch34xConnect => '连接';

  @override
  String get ch34xOpLogTitle => '操作日志';

  @override
  String get ch34xClearLogTooltip => '清空日志';

  @override
  String get ch34xOpLogEmptyTitle => '暂无操作日志';

  @override
  String get ch34xOpLogEmptyDesc => '执行读取或写入寄存器后将在此记录';

  @override
  String get ch34xExcelFilter => 'Excel 工作簿';

  @override
  String get ch34xNoRegSelectedTitle => '未选择寄存器';

  @override
  String get ch34xNoRegSelectedDesc => '从列表选择或新建寄存器后编辑位域定义';

  @override
  String get ch34xChipConfigTitle => '芯片配置';

  @override
  String get ch34xExportExcel => '导出 Excel';

  @override
  String get ch34xFieldModuleName => '模块名称';

  @override
  String get ch34xFieldVersion => '版本';

  @override
  String get ch34xFieldInterfaceType => '接口类型';

  @override
  String get ch34xFieldSpeedKhz => '速率 (kHz)';

  @override
  String get ch34xDeselectAll => '取消全选';

  @override
  String get ch34xAddRegister => '添加寄存器';

  @override
  String ch34xDeleteCount(int count) {
    return '删除 ($count)';
  }

  @override
  String get ch34xBitWidthLabel => '位宽';

  @override
  String get ch34xRegEditTitle => '寄存器编辑';

  @override
  String get ch34xDeleteRegisterTooltip => '删除寄存器';

  @override
  String get ch34xFieldRegName => '寄存器名称';

  @override
  String get ch34xFieldOffsetHex => '偏移 (HEX)';

  @override
  String get ch34xBitFieldSectionTitle => '位域定义';

  @override
  String get ch34xAddBitField => '+ 添加位域';

  @override
  String get ch34xBitFieldFull => '位域已满';

  @override
  String get ch34xNoBitFieldHint => '暂无位域，点击添加';

  @override
  String get ch34xFieldName => '名称';

  @override
  String get ch34xFieldHighBit => '高位';

  @override
  String get ch34xFieldLowBit => '低位';

  @override
  String get ch34xFieldDescription => '描述';

  @override
  String get ch34xRemoveBitFieldTooltip => '移除位域';

  @override
  String get ch34xReadAll => '全部读取';

  @override
  String get ch34xWriteAll => '全部写入';

  @override
  String get ch34xRegModifiedUnsaved => '已修改（未写入）';

  @override
  String get ch34xDefaultValue => '默认值';

  @override
  String get ch34xRead => '读取';

  @override
  String get ch34xWrite => '写入';

  @override
  String get ch34xLoadRegMapTitle => '加载芯片寄存器映射';

  @override
  String get ch34xLoadRegMapDesc => '拖入 .xlsx 文件或点击下方按钮加载';

  @override
  String get ch34xLoadExcel => '加载 Excel';

  @override
  String get ch34xLoadExcelTable => '加载 Excel 配置表';

  @override
  String get ch34xSelectRegDetailHint => '选中寄存器后查看详情';

  @override
  String get ch34xI2cConfigTitle => 'I2C 通信配置';

  @override
  String get ch34xFieldRegAddr => '寄存器地址';

  @override
  String get ch34xFieldReadLength => '读取长度';

  @override
  String get ch34xWriteDataHexLabel => '写入数据 (HEX)';

  @override
  String get ch34xWriteDataHexPlaceholder => '例如：1A FF 00';

  @override
  String get ch34xBusScanTitle => 'I2C 设备探测';

  @override
  String get ch34xStartScan => '开始扫描';

  @override
  String ch34xScanningProgress(int progress) {
    return '扫描中… $progress/128';
  }

  @override
  String ch34xFoundDevices(int count) {
    return '发现 $count 个设备';
  }

  @override
  String get ch34xCommLogTitle => '通信日志';

  @override
  String get ch34xWaitingOp => '等待操作…';

  @override
  String commStatusSummary(int open, int connected) {
    return '接口通信 · $open 个会话 · $connected 个连接已打开';
  }

  @override
  String get commNoRecordsToLocate => '当前会话暂无可定位的数据记录';

  @override
  String get commResizeSendBarSemantics => '调整发送区高度，双击复位';

  @override
  String get commResizeSidebarSemantics => '调整会话栏宽度，双击复位';

  @override
  String get commExpandSessionListTooltip => '展开会话列表';

  @override
  String get commExitFocusTooltip => '退出专注模式 (F11)';

  @override
  String get commResizeGroupSemantics => '调整会话组比例，双击复位';

  @override
  String get commNewSessionTooltip => '新建会话';

  @override
  String get commNoOpenSessionTitle => '未打开通信会话';

  @override
  String get commNoOpenSessionDesc => '双击右侧会话列表中的会话以打开';

  @override
  String get commPhaseOpen => '已连接';

  @override
  String get commPhaseOpening => '正在连接';

  @override
  String get commPhaseReconnecting => '正在重新连接';

  @override
  String get commPhaseListening => '等待 TCP 客户端连接';

  @override
  String get commPhaseDisconnecting => '正在断开';

  @override
  String get commPhaseDisconnectFailed => '断开失败';

  @override
  String get commPhaseFailed => '连接失败';

  @override
  String get commPhaseReleasing => '正在释放连接资源';

  @override
  String get commPhaseClosed => '未连接';

  @override
  String commCloseTabTooltip(String title) {
    return '关闭 $title';
  }

  @override
  String get commSidebarTabSessions => '会话';

  @override
  String get commSidebarTabQuickCommands => '快捷指令';

  @override
  String get commSidebarPanelOptionsTooltip => '面板选项';

  @override
  String get commSidebarSplit => '拆分';

  @override
  String get commSidebarUnsplit => '取消拆分';

  @override
  String get commSidebarClosePane => '关闭当前窗口';

  @override
  String get commCollapseSessionListTooltip => '折叠会话列表';

  @override
  String get commResizeToolHeightSemantics => '调整工具区域高度，双击复位';

  @override
  String get commDropSplitLeft => '拆分到左侧';

  @override
  String get commDropSplitRight => '拆分到右侧';

  @override
  String get commDropSplitTop => '拆分到上方';

  @override
  String get commDropSplitBottom => '拆分到下方';

  @override
  String get commDropMergeTabs => '合并到标签页';

  @override
  String get commActionNewSession => '新建会话';

  @override
  String get commActionOpenSession => '打开会话';

  @override
  String get commActionDuplicateSession => '复制会话';

  @override
  String get commActionDeleteSession => '删除会话';

  @override
  String get commActionSessionConfig => '会话配置';

  @override
  String commDuplicateNameSuffix(String name) {
    return '$name（副本）';
  }

  @override
  String get commErrColorFormat => '请输入六位十六进制颜色，例如 #3A78D4';

  @override
  String get commErrSessionDeleted => '会话已删除';

  @override
  String get commErrSessionChanged => '会话配置已变更，请重新打开';

  @override
  String get commEditDisconnectHint => '请在会话中断开连接后再编辑。';

  @override
  String get commFilterPlaceholder => '筛选';

  @override
  String get commClearFilterSemantics => '清空筛选';

  @override
  String get commToolbarConnectedTooltip => '已连接 · 点击断开';

  @override
  String commToolbarReconnectingTooltip(String detail) {
    return '已断开（$detail）· 点击停止';
  }

  @override
  String get commToolbarConnectingTooltip => '正在连接 · 点击取消';

  @override
  String get commToolbarListeningTooltip => '正在监听 · 点击停止';

  @override
  String get commToolbarDisconnectedTooltip => '未连接 · 点击连接';

  @override
  String commToolbarTrafficTooltip(
    int rxBytes,
    int rxPackets,
    int txBytes,
    int txPackets,
    String chartHint,
  ) {
    return '接收 $rxBytes B ($rxPackets 次) · 发送 $txBytes B ($txPackets 次)$chartHint';
  }

  @override
  String get commToolbarTrafficCloseHint => ' · 点击关闭流量统计图表';

  @override
  String get commToolbarTrafficOpenHint => ' · 点击查看流量统计图表';

  @override
  String get commToolbarCloseChartSemantics => '关闭流量统计图表';

  @override
  String get commToolbarOpenChartSemantics => '查看流量统计图表';

  @override
  String get commModeDebug => '调试';

  @override
  String get commModeTerminal => '终端';

  @override
  String get commSearchCloseTooltip => '关闭查找';

  @override
  String commHistoryWriteErrorToast(String error) {
    return '$error。请检查磁盘空间和写入权限，再右键选择「恢复记录」。';
  }

  @override
  String commHistoryGapMissedToast(int missed) {
    return '历史有缺口 · 覆盖 $missed 条接收记录';
  }

  @override
  String commHistoryGapOverrunToast(int overruns) {
    return '历史有缺口 · 串口接收溢出 $overruns 次';
  }

  @override
  String get commSerialPortEmpty => '未发现可用串口，可手动输入串口名';

  @override
  String get commSerialPortPlaceholder => '选择或输入串口';

  @override
  String get commSerialPortSelectTooltip => '选择串口';

  @override
  String get commBaudRateInvalid => '请输入有效的正整数';

  @override
  String get commBaudRatePresetsTooltip => '常用波特率';

  @override
  String get commNoSavedParserProtocols => '协议库中暂无已保存的解析协议，请先在协议编辑页保存';

  @override
  String get commSelectParserProtocolTitle => '选择解析协议';

  @override
  String get commHistoryRotatedToast => '部分较早历史已轮换';

  @override
  String get commHistoryScrollbarSemantics => '会话历史滚动条';

  @override
  String commReadHistoryFailed(String error) {
    return '读取历史失败：$error';
  }

  @override
  String commClearHistoryFailed(String error) {
    return '清空历史失败：$error';
  }

  @override
  String commFrameGapRangeError(int min, int max) {
    return '请输入 $min ~ $max 之间的整数';
  }

  @override
  String get commPausedBadge => '已暂停';

  @override
  String commPausedBadgeWithCount(int count) {
    return '已暂停 +$count';
  }

  @override
  String get commJumpToLatest => '回到最新';

  @override
  String get commSearchHexPlaceholder => 'HEX 如 AA 55';

  @override
  String get commSearchHistoryPlaceholder => '跨历史查找…';

  @override
  String get commSearchMatchModeTooltip => '匹配模式';

  @override
  String get commSearchDirectionTooltip => '方向筛选';

  @override
  String get commCopyNoBytes => '选中报文没有可复制的字节';

  @override
  String commCopiedBytesToast(int count, String format) {
    return '已复制 $count 字节 ($format)';
  }

  @override
  String get commFormatText => '文本';

  @override
  String get commFormatHexAscii => 'HEX+ASCII（并排对照）';

  @override
  String get commMenuFindShortcut => '查找 (Ctrl+Shift+F)';

  @override
  String get commMenuPauseDisplay => '暂停显示';

  @override
  String commMenuPauseDisplayBacklog(int count) {
    return '暂停显示 (+$count)';
  }

  @override
  String get commMenuDisplayFormat => '显示格式';

  @override
  String get commMenuTextEncoding => '文本编码';

  @override
  String get commMenuFramingMode => '分包方式';

  @override
  String get commMenuSelectParserProtocol => '选择解析协议…';

  @override
  String get commMenuTimeoutLabel => '超时时间';

  @override
  String get commMenuViewOptions => '视图选项';

  @override
  String get commMenuWordWrap => '自动换行';

  @override
  String get commMenuHideReceive => '隐藏接收';

  @override
  String get commMenuFollowLatest => '跟随最新数据';

  @override
  String get commMenuClearSession => '清空会话';

  @override
  String commExportDoneToast(int bytes) {
    return '导出完成（$bytes B）';
  }

  @override
  String commExportFailedToast(String error) {
    return '导出失败：$error';
  }

  @override
  String get commMenuSessionMode => '会话模式';

  @override
  String get commMenuGutter => '左边距栏';

  @override
  String get commMenuGutterBlank => '空白';

  @override
  String get commMenuGutterLineNo => '行号';

  @override
  String get commMenuGutterSymbol => '符号';

  @override
  String get commMenuGutterArrows => '使用收发箭头';

  @override
  String get commMenuGutterTimestamp => '时间戳';

  @override
  String get commMenuGutterTimestampMs => '时间戳显示毫秒';

  @override
  String get commMenuGutterWidePadding => '加宽左侧空白';

  @override
  String get commMenuFontZoom => '字号缩放';

  @override
  String get commMenuZoomIn => '放大字号';

  @override
  String get commMenuZoomOut => '缩小字号';

  @override
  String get commMenuZoomReset => '重置字号';

  @override
  String get commMenuRecoverHistory => '恢复记录';

  @override
  String get commMenuSessionLayout => '会话组布局';

  @override
  String get commMenuFocusMode => '专注模式 (F11)';

  @override
  String get commMenuSplitRight => '向右拆分';

  @override
  String get commMenuSplitDown => '向下拆分';

  @override
  String get commMenuMergeGroups => '合并会话组';

  @override
  String commProtocolLogSavedPath(String path) {
    return '保存路径：$path';
  }

  @override
  String commProtocolLogReason(String reason) {
    return '状态说明：$reason';
  }

  @override
  String get commProtocolLogCopied => '已复制协议日志';

  @override
  String get commProtocolLogTitle => '协议日志';

  @override
  String get commProtocolLogCopyTooltip => '复制日志';

  @override
  String get commProtocolLogCloseTooltip => '关闭协议日志';

  @override
  String get commProtocolLogEmptyIdle => '暂无协议日志，启动传输后在此实时查看打印';

  @override
  String get commProtocolLogEmptyRunning => '当前任务暂无日志打印';

  @override
  String get commProtocolLogJumpTooltip => '双击定位数据区到该时间戳';

  @override
  String rttControlFailed(String error) {
    return 'RTT 控制失败：$error';
  }

  @override
  String get rttAllLabel => '全部';

  @override
  String rttTerminalCount(int count) {
    return '$count 终端';
  }

  @override
  String get rttSourceUnconfirmed => '[RTT 来源未确认]';

  @override
  String get rttSelectUp => '上行通道';

  @override
  String get rttSelectDown => '下行通道';

  @override
  String get rttReadOnly => '只读，未选择可用的下行通道';

  @override
  String get rttUpUnavailable => '上行通道不可用，请重新选择';

  @override
  String get rttSwitchPending => '正在切换通道，请稍候';

  @override
  String get rttUnconfirmed => 'RTT 通道未确认，已暂停发送，请重新连接';

  @override
  String get rttChannelUnavailable => '无可用通道';

  @override
  String get rttSelectChannel => '请选择通道';

  @override
  String get rttChannelsBusy => '当前连接正在执行任务或已被桥接客户端占用，请稍后再切换通道';

  @override
  String get rttChannelRejected => '驱动拒绝切换，保留原通道';

  @override
  String get rttPreferenceFailed => '无法保存失焦释放设置';

  @override
  String rttResumeFailed(String error) {
    return '探针恢复失败：$error';
  }

  @override
  String rttReleaseFailed(String error) {
    return '探针释放失败：$error';
  }

  @override
  String get rttChannelsTitle => 'RTT 通道';

  @override
  String get rttChannel0Label => 'Ch0 · Terminal (含虚拟终端)';

  @override
  String rttChannelRawLabel(int index) {
    return 'Ch$index · 原始通道';
  }

  @override
  String get rttVtFilterTitle => '虚拟终端过滤 (Ch0)';

  @override
  String rttVtFilterSelected(int count) {
    return '虚拟终端过滤 (已选 $count 项)';
  }

  @override
  String get rttTargetControlTitle => '目标控制';

  @override
  String get rttRescanCb => '重扫 CB';

  @override
  String rttStopLocalServer(int port, int clients) {
    return '停止本地 RTT Server :$port ($clients)';
  }

  @override
  String get rttStartLocalServer => '开启本地 RTT Server 共享 (:19021)';

  @override
  String rttVtSemantics(String label) {
    return '虚拟终端 $label';
  }

  @override
  String get rttToolbarTooltip => 'RTT 运行时控制（通道 / 虚拟终端 / Reset / Halt）';

  @override
  String rttToolbarSemantics(String label) {
    return 'RTT 控制菜单 $label';
  }

  @override
  String get rttPickerTitle => '选择目标芯片';

  @override
  String rttPickerSummary(String source, int count) {
    return '$source · $count 颗';
  }

  @override
  String get rttPickerReloadTooltip => '重新读取芯片库';

  @override
  String get rttPickerAllVendors => '全部厂商';

  @override
  String get rttPickerSearchPlaceholder => '输入芯片型号筛选（如 APM32F107 / STM32F4）';

  @override
  String get rttPickerAllCores => '全部内核';

  @override
  String get rttPickerColVendor => '厂商';

  @override
  String get rttPickerColDevice => '芯片型号';

  @override
  String get rttPickerColCore => '内核';

  @override
  String get rttPickerLoading => '正在读取芯片库…';

  @override
  String get rttPickerLoadFailed => '读取失败';

  @override
  String rttPickerMatchedCount(int matched, int total, String selected) {
    return '已匹配 $matched / $total 颗芯片$selected';
  }

  @override
  String rttPickerSelectedSuffix(String name) {
    return ' · 当前已选：$name';
  }

  @override
  String get rttPickerLoadErrorTitle => '无法加载芯片列表';

  @override
  String get rttPickerEmptyTitle => '未找到匹配的芯片';

  @override
  String get rttPickerEmptyDesc => '请调整厂商、内核或型号关键词，或在表单中直接手动输入型号';

  @override
  String get connProtoTcpClient => 'TCP 客户端';

  @override
  String get connProtoTcpServer => 'TCP 服务端';

  @override
  String connSerialPrefix(String text) {
    return '串口 · $text';
  }

  @override
  String get connSerialManual => '串口 · 手动输入';

  @override
  String connNicPrefix(String text) {
    return '网卡 · $text';
  }

  @override
  String get connSerialInterface => '串口接口';

  @override
  String get connNicInterface => '网卡接口';

  @override
  String get connRefreshInterfacesTooltip => '刷新接口列表';

  @override
  String connLocalPortRangeError(String protocol) {
    return '$protocol本地端口须为 0 至 65535';
  }

  @override
  String connFieldRequired(String label) {
    return '请填写$label';
  }

  @override
  String get connFieldIntegerRequired => '请输入整数';

  @override
  String get connInterfaceProtocol => '接口协议';

  @override
  String get connSectionBusAttributes => '总线属性';

  @override
  String get connFieldSerialPort => '串口名称';

  @override
  String get connFieldSerialPortHint => '例如 COM3';

  @override
  String get connFieldBaudRate => '波特率';

  @override
  String get connFieldDataBits => '数据位';

  @override
  String get connFieldStopBits => '停止位';

  @override
  String get connFieldParity => '校验位';

  @override
  String get connFieldFlowControl => '流控';

  @override
  String get connSectionLinkParams => '连接参数';

  @override
  String get connFieldLocalIp => '本地 IP';

  @override
  String get connFieldAutoSelect => '自动选择';

  @override
  String get connFieldLocalPortAuto => '本地端口（0 或留空自动）';

  @override
  String get connFieldRemoteHost => '远端地址';

  @override
  String get connFieldRemotePort => '远端端口';

  @override
  String get connFieldAutoReconnect => '自动重连';

  @override
  String get connFieldUdpBroadcast => 'UDP 广播';

  @override
  String get connFieldDestHost => '目的地址';

  @override
  String get connFieldDestPort => '目的端口';

  @override
  String get connFieldSessionNameOptional => '会话名称（可选）';

  @override
  String get connFieldSessionNameHint => '留空将使用接口名称';

  @override
  String get connTabSerial => '串口';

  @override
  String get connTabNetwork => '网络';

  @override
  String get rttSectionBackend => '驱动后端';

  @override
  String get rttHintDetectingDll => '（正在检测本机 DLL…）';

  @override
  String rttHintDllDetected(String version) {
    return '（推荐 · 已探测本机 DLL$version）';
  }

  @override
  String get rttHintDllNotFound => '（未检测到本机 DLL）';

  @override
  String get rttHintDetecting => '（正在检测…）';

  @override
  String rttHintProbesReady(int count) {
    return '（已就绪 · $count 个探针）';
  }

  @override
  String get rttHintSidecarMissing => '（未检测到 Sidecar）';

  @override
  String get rttFieldBackendMode => '连接方式';

  @override
  String get rttBackendTcpServerDetail => '本地 RTT Server (TCP · 支持 IDE 调试共存)';

  @override
  String get rttRefreshProbeStatusTooltip => '刷新探针与 DLL 探测状态';

  @override
  String get rttSectionLocalServerParams => '本地 RTT Server 参数';

  @override
  String get rttSectionJlinkProbeTarget => 'J-Link 探针与目标';

  @override
  String get rttSectionProbeRsProbeTarget => 'probe-rs 探针与目标';

  @override
  String get rttFieldTargetDevice => '目标芯片型号';

  @override
  String get rttFieldTargetDeviceHint => '例如 STM32F407VG';

  @override
  String get rttPickDeviceTooltip => '从芯片库选择目标芯片';

  @override
  String get rttFieldProbeSerialOptional => '探针序列号（可选）';

  @override
  String get rttFieldProbeSerialHint => '留空自动连接首个探针';

  @override
  String get rttFieldDebugInterface => '调试接口';

  @override
  String get rttFieldDebugSpeed => '调试速率';

  @override
  String get rttFieldJlinkDllPathOptional => 'JLink_x64.dll 路径（可选）';

  @override
  String rttFieldJlinkDllAutoDetected(String path) {
    return '已自动探测：$path';
  }

  @override
  String get rttFieldJlinkDllAutoHint => '留空自动从本机 SEGGER 安装目录探测';

  @override
  String get rttFieldHotAttach => '无侵入热挂接（连接时不复位目标芯片）';

  @override
  String get rttAutoFirstProbe => '自动连接首个可用探针';

  @override
  String rttAutoFirstProbeCount(int count) {
    return '自动连接首个可用探针（共 $count 个）';
  }

  @override
  String rttProbeSelectedPrefix(String probe) {
    return '已指定 · $probe';
  }

  @override
  String get rttFieldDiscoveredProbes =>
      '已发现的调试探针（CMSIS-DAP / ST-Link / ESP-JTAG / WCH-Link）';

  @override
  String get rttProbeRsJlinkWarning =>
      '提示：probe-rs 连接 J-Link 需使用 Zadig 切换 WinUSB 驱动（会影响 Keil/Ozone）；如用官方驱动推荐切回「J-Link DLL 直连」。';

  @override
  String get rttAutoReconnectTcp => '断开后自动重连（IDE 重启 RTT Server 后自动续接）';

  @override
  String get rttAutoReconnectUsb => 'USB 断开后自动重连（重新接入 USB 后自动续接；烧录/复位默认自动续接）';

  @override
  String get rttSectionControlBlockChannels => 'RTT 控制块与通道';

  @override
  String get rttFieldCbLocation => '控制块定位 (_SEGGER_RTT)';

  @override
  String get rttFieldUpChannel => 'Up 通道';

  @override
  String get rttFieldDownChannel => 'Down 通道';

  @override
  String get rttFieldCbAddressHex => '控制块地址 (HEX)';

  @override
  String get rttFieldCbAddressHint => '例如 0x20001240';

  @override
  String get rttFieldScanStartAddr => '扫描起始地址';

  @override
  String get rttFieldScanSize => '扫描大小';

  @override
  String get rttFieldElfPath => '固件 .elf 路径';

  @override
  String get rttFieldElfPathHint => '例如 build/firmware.elf';

  @override
  String get rttElfServerNote => '本地解析 _SEGGER_RTT，服务器须支持 SetRTTAddr 指令。';

  @override
  String get trafficChartNotReady => '图表画布尚未就绪，请稍后重试';

  @override
  String get trafficPngEncodeFailed => 'PNG 图像编码失败';

  @override
  String trafficExportedToast(String format, String size) {
    return '已导出 $format（$size）';
  }

  @override
  String get trafficBackTooltip => '返回数据区 (Esc)';

  @override
  String get trafficBackSemantics => '返回数据区';

  @override
  String get trafficBackButton => '返回';

  @override
  String get trafficTitle => '流量统计';

  @override
  String trafficRangeSemantics(String preset) {
    return '时间跨度 $preset';
  }

  @override
  String get trafficAutoScaleTooltip =>
      '开启时纵轴随视口峰值自动缩放；关闭或按住 Ctrl+滚轮 可手动缩放纵轴量程';

  @override
  String get trafficAutoScaleLabel => '自动缩放';

  @override
  String get trafficExportTooltip => '导出流量统计图表';

  @override
  String get trafficExportEmptyTooltip => '暂无流量数据可导出';

  @override
  String get trafficExportHtml => '交互式图表报告 (.html)';

  @override
  String get trafficExportPng => '图表高清图片 (.png)';

  @override
  String get trafficExportCsv => '原始采样数据 (.csv)';

  @override
  String get trafficExporting => '导出中…';

  @override
  String get trafficTotalRx => '累计接收 (RX)';

  @override
  String get trafficTotalTx => '累计发送 (TX)';

  @override
  String trafficFramesCount(int count) {
    return '$count 帧';
  }

  @override
  String get trafficPeakRate => '峰值速率';

  @override
  String get trafficAvgRate => '平均速率';

  @override
  String trafficAvgRateDuration(int sec) {
    return '平均速率 (${sec}s)';
  }

  @override
  String get trafficEmptyTitle => '暂无流量数据';

  @override
  String get trafficEmptyDesc => '产生首笔收发数据后将自动绘制实时吞吐曲线';

  @override
  String trafficToggleCurveSemantics(String label) {
    return '切换 $label 曲线';
  }

  @override
  String get termReadOnlyTransferToast => '当前有协议传输任务独占发送通道，终端暂为只读';

  @override
  String get termDisconnectedToast => '通信连接未打开，请先点击连接';

  @override
  String get termSendFailed => '发送失败';

  @override
  String termCopiedCharsToast(int count) {
    return '已复制 $count 字符';
  }

  @override
  String get termMultilinePasteTitle => '确认多行粘贴';

  @override
  String termMultilinePasteContent(int count) {
    return '剪贴板包含换行符（共 $count 字符），在非括号粘贴模式下可能立即执行多条命令，是否继续粘贴？';
  }

  @override
  String get termContinuePaste => '继续粘贴';

  @override
  String get termExportPlainLabel => '纯文本';

  @override
  String get termExportVtLabel => 'ANSI/VT 日志';

  @override
  String get termExportHtmlLabel => 'HTML 文档';

  @override
  String get termExportEmptyToast => '当前终端无可导出内容';

  @override
  String termExportedToToast(String path) {
    return '已导出至 $path';
  }

  @override
  String get termInitFailedTitle => '终端引擎初始化失败';

  @override
  String get termUnknownError => '未知错误';

  @override
  String get termSwitchToDebug => '切换回调试模式';

  @override
  String get termSearchPlaceholder => '查找终端历史…';

  @override
  String get termSearchPrevTooltip => '上一处（向历史方向）';

  @override
  String get termSearchNextTooltip => '下一处（向最新方向）';

  @override
  String termJumpToLatestBelow(int lines) {
    return '回到最新 (下方 $lines 行)';
  }

  @override
  String get termMenuCopySelection => '复制选区 (Ctrl+Shift+C)';

  @override
  String get termMenuPaste => '粘贴 (Ctrl+Shift+V)';

  @override
  String get termMenuOptions => '终端开关';

  @override
  String get termMenuLocalEcho => '本地回显';

  @override
  String get termMenuImplicitCrOnLf => '接收 LF 自动补 CR';

  @override
  String get termMenuForceBracketedPaste => '强制开启括号粘贴 (DEC 2004)';

  @override
  String get termMenuSemanticHighlight => '语义关键词高亮';

  @override
  String get termMenuEnterEol => 'Enter 行尾';

  @override
  String get termMenuColumns => '终端列宽';

  @override
  String get termMenuColsAuto => '自适应窗口';

  @override
  String get termMenuCols80 => '固定 80 列';

  @override
  String get termMenuCols120 => '固定 120 列';

  @override
  String get termMenuExportPlain => '导出终端纯文本 (.txt)';

  @override
  String get termMenuExportVt => '导出终端 ANSI/VT 日志 (.log)';

  @override
  String get termMenuExportHtml => '导出终端 HTML (.html)';

  @override
  String get termMenuClearScreen => '清屏（保留回滚历史）';

  @override
  String get termMenuResetTerminal => '重置终端（清空屏幕与回滚）';

  @override
  String qcCopySuffix(String name) {
    return '$name 副本';
  }

  @override
  String get qcClearTitle => '清空快捷指令';

  @override
  String qcClearContent(int count) {
    return '确定清空全部 $count 条快捷指令吗？';
  }

  @override
  String get qcSavedToast => '快捷指令配置已保存';

  @override
  String qcSaveFailedToast(String error) {
    return '保存快捷指令失败：$error';
  }

  @override
  String get qcActionSend => '发送';

  @override
  String qcActionCopyCount(int count) {
    return '复制 ($count 项)';
  }

  @override
  String qcActionDeleteCount(int count) {
    return '删除 ($count 项)';
  }

  @override
  String get qcNewTextCommand => '文本命令…';

  @override
  String get qcNewHexCommand => 'HEX 命令…';

  @override
  String get qcNewFileCommand => '文件命令…';

  @override
  String get qcFindEllipsis => '查找…';

  @override
  String get qcSort => '排序';

  @override
  String get qcSortNameAsc => '按名称升序';

  @override
  String get qcSortNameDesc => '按名称降序';

  @override
  String get qcSortByKind => '按类型排序';

  @override
  String get qcImportEllipsis => '导入…';

  @override
  String get qcExportEllipsis => '导出…';

  @override
  String get qcNoAvailableInterfaces => '暂无可用接口（请先连接会话）';

  @override
  String qcAllAvailableInterfaces(int count) {
    return '全部可用接口 ($count)';
  }

  @override
  String get qcNoFileSelected => '(未选择文件)';

  @override
  String qcBatchInfo(int delayMs, int repeatCount) {
    return '延迟 ${delayMs}ms · 重复 $repeatCount 次';
  }

  @override
  String get qcProtocolDeleted => '未选择协议（原协议已删除）';

  @override
  String get qcColKind => '类型';

  @override
  String get qcColDelay => '延迟';

  @override
  String get qcColRepeat => '重复';

  @override
  String get qcColData => '数据';

  @override
  String get qcFilterPlaceholder => '筛选';

  @override
  String get qcClearFilterSemantics => '清空筛选';

  @override
  String get qcDisableAllTooltip => '全部取消启用';

  @override
  String get qcEnableAllTooltip => '全部启用';

  @override
  String get qcEmptyList => '暂无快捷指令';

  @override
  String get qcNoMatching => '无匹配指令';

  @override
  String get qcCreateCommand => '新建快捷指令';

  @override
  String qcDelayCellTooltip(int delayMs) {
    return '发送后延迟 $delayMs ms（双击编辑）';
  }

  @override
  String qcRepeatCellTooltip(int repeatCount) {
    return '重复 $repeatCount 次（双击编辑）';
  }

  @override
  String get qcSelectInterfaceFirstTooltip => '请先在底部选择至少一个可用接口';

  @override
  String qcSendNamedTooltip(String name) {
    return '发送「$name」';
  }

  @override
  String get qcSendFileWithProtocolTooltip => '使用协议发送文件';

  @override
  String get qcSendToSelectedTooltip => '发送到已选接口';

  @override
  String get qcModeSingle => '单次';

  @override
  String get qcModeLoop => '循环';

  @override
  String qcSelectedInterfacesTooltip(String names) {
    return '已选接口：$names';
  }

  @override
  String get qcSelectTargetInterfacesTooltip => '点击选择发送接口（未选择时不可发送）';

  @override
  String qcInterfaceCount(int count) {
    return '接口 $count';
  }

  @override
  String get qcSelectOneInterfaceTooltip => '请先选择至少一个可用接口';

  @override
  String get qcStopBatchTooltip => '停止批量发送';

  @override
  String get qcStartBatchTooltip => '启动批量发送';

  @override
  String get qcStop => '停止';

  @override
  String get qcDelayRangeError => '延迟须为 0 ~ 3600000 之间的整数';

  @override
  String get qcRepeatRangeError => '重复次数须为不小于 1 的整数';

  @override
  String get qcFilePathRequired => '请选择或输入本地文件路径';

  @override
  String get qcFileProtocolRequired => '请从协议库中选择文件发送协议';

  @override
  String get qcHexFormatInvalid => 'HEX 格式不合法，请输入有效的十六进制字符（0-9、A-F）';

  @override
  String get qcPayloadOrEolRequired => '请输入发送数据或勾选行尾';

  @override
  String get qcKindText => '文本';

  @override
  String get qcKindFile => '文件';

  @override
  String qcEditorEditTitle(String hint) {
    return '编辑 · $hint';
  }

  @override
  String get qcEditorAddTitle => '添加数据项';

  @override
  String get qcEditorNamePlaceholder => '名称（选填，留空显示发送图标）';

  @override
  String get qcEditorFilePathPlaceholder => '本地文件路径';

  @override
  String get qcEditorNoFileProtocols => '协议库中暂无可用文件发送协议';

  @override
  String get qcEditorProtocolDeleted => '原协议已删除，请重新选择';

  @override
  String get qcEditorHexPlaceholder => 'HEX 字节（如 42 4C 20 24）';

  @override
  String get qcEditorTextPlaceholder => '发送文本数据';

  @override
  String get qcEditorDelayUnitTooltip => '单位：ms';

  @override
  String get qcJsonFileFilter => 'JSON 文件';

  @override
  String get qcImportEmptyToast => '配置文件中不包含有效的快捷指令';

  @override
  String get qcImportTitle => '导入快捷指令';

  @override
  String qcImportContent(int count) {
    return '检测到 $count 条快捷指令，请选择导入方式：';
  }

  @override
  String get qcImportAppend => '追加到列表';

  @override
  String get qcImportReplace => '覆盖当前列表';

  @override
  String qcImportedToast(int count) {
    return '已导入 $count 条快捷指令';
  }

  @override
  String qcImportFailedToast(String error) {
    return '导入失败：$error';
  }

  @override
  String get qcExportConfirmButton => '导出快捷指令配置';

  @override
  String qcExportedToast(int count) {
    return '已导出 $count 条快捷指令';
  }

  @override
  String get tagIconSquare => '方块';

  @override
  String get tagIconCircle => '圆点';

  @override
  String get tagIconTerminal => '终端';

  @override
  String get tagIconSerial => '串口';

  @override
  String get tagIconChip => '芯片';

  @override
  String get tagIconBoard => '开发板';

  @override
  String get tagIconNetwork => '网络';

  @override
  String get tagIconLan => '局域网';

  @override
  String get tagIconSensor => '传感器';

  @override
  String get tagIconPower => '电源';

  @override
  String get tagIconDebug => '调试';

  @override
  String get tagIconBookmark => '书签';

  @override
  String get tagFieldLabel => '会话标签';

  @override
  String get tagPickIconTooltip => '选择标签图标';

  @override
  String get tagPickColorTooltip => '打开取色板';

  @override
  String get tagPickColorTitle => '选择标签颜色';

  @override
  String get sendBarKindFileSend => '文件发送';

  @override
  String get sendBarKindFileReceive => '文件接收';

  @override
  String get sendBarKindInteraction => '协议交互';

  @override
  String get sendBarSelectReceiveDir => '选择接收文件目录';

  @override
  String get sendBarPhaseRunning => '执行中';

  @override
  String get sendBarPhaseSucceeded => '已完成';

  @override
  String get sendBarPhaseFailed => '失败';

  @override
  String get sendBarPhaseCancelled => '已停止';

  @override
  String get sendBarPhaseNotExecuted => '未执行';

  @override
  String get sendBarKindShortSend => '发送';

  @override
  String get sendBarKindShortReceive => '接收';

  @override
  String get sendBarKindShortInteraction => '交互';

  @override
  String sendBarTransferDetailTitle(String protocolName) {
    return '文件传输 · $protocolName';
  }

  @override
  String sendBarDetailFile(String fileName) {
    return '文件：$fileName';
  }

  @override
  String get sendBarLoopIntervalInvalid => '请输入有效的整数毫秒';

  @override
  String sendBarSendToTitle(String name) {
    return '向 $name 发送';
  }

  @override
  String get sendBarHexPlaceholder =>
      '输入 HEX 字节（如 01 03 00 00 00 02，支持粘贴 0x01,0x03 后点格式化）';

  @override
  String get sendBarTextPlaceholder => '输入发送内容（Enter 发送，Alt+Enter 换行）';

  @override
  String get sendBarNoLineEnding => '无行尾';

  @override
  String sendBarToolsTransferTooltip(String kind) {
    return '发送工具菜单（文件传输 · $kind）';
  }

  @override
  String sendBarLoopingStatus(int ms) {
    return '循环中 ${ms}ms';
  }

  @override
  String sendBarToolsTooltip(String summary) {
    return '发送工具菜单（$summary）';
  }

  @override
  String sendBarMenuSendMode(String mode) {
    return '发送模式 ($mode)';
  }

  @override
  String get sendBarStopTransfer => '停止传输';

  @override
  String get sendBarViewTransferDetails => '查看传输详情';

  @override
  String get sendBarClearTaskStatus => '清空任务状态';

  @override
  String sendBarMenuSendFormat(String format) {
    return '发送格式 ($format)';
  }

  @override
  String get sendBarFormatHex => '格式化 HEX';

  @override
  String sendBarMenuLineEnding(String label) {
    return '行尾设置 ($label)';
  }

  @override
  String sendBarMenuChecksum(String label) {
    return '自动校验 ($label)';
  }

  @override
  String get sendBarBuildFrameEllipsis => '协议构帧…';

  @override
  String get sendBarMenuLoopRunning => '循环发送 (运行中)';

  @override
  String get sendBarMenuLoop => '循环发送';

  @override
  String get sendBarStopLoop => '停止循环发送';

  @override
  String get sendBarStartLoop => '开始循环发送';

  @override
  String get sendBarLoopIntervalLabel => '循环间隔';

  @override
  String get sendBarMenuHistory => '发送历史';

  @override
  String sendBarMenuHistoryCount(int count) {
    return '发送历史 ($count)';
  }

  @override
  String get sendBarNoHistory => '暂无发送历史';

  @override
  String get sendBarClearInput => '清空输入';

  @override
  String get sendBarPickDir => '选择目录';

  @override
  String get sendBarPickFile => '选择文件';

  @override
  String get sendBarClearPathTooltip => '清空路径';

  @override
  String get sendBarReadyZero => '就绪 · 0%';

  @override
  String get sendBarRowTransferType => '传输类型';

  @override
  String get sendBarLogButton => '日志';

  @override
  String get sendBarCollapseLogTooltip => '收起协议日志';

  @override
  String get sendBarExpandLogTooltip => '展开协议日志';

  @override
  String get sendBarRowInteractionProtocol => '交互协议';

  @override
  String sendBarNoProtocolsForKind(String kind) {
    return '协议库中暂无可用的「$kind」交互协议';
  }

  @override
  String get sendBarRowSendFile => '发送文件';

  @override
  String get sendBarSendFileOptionalHint => '选择或输入待发送文件路径（可选）';

  @override
  String get sendBarSendFileHint => '选择或输入待发送文件路径';

  @override
  String get sendBarRowReceivePath => '接收路径';

  @override
  String get sendBarReceivePathOptionalHint => '选择或输入接收文件保存目录（可选）';

  @override
  String get sendBarReceivePathHint => '选择或输入接收文件保存目录';

  @override
  String get sendBarRowProgress => '传输进度';

  @override
  String get sendBarClickStopLoopTooltip => '点击停止循环发送';

  @override
  String get sendBarTransferCollapsed => '文件传输区已折叠';

  @override
  String get sendBarSendCollapsed => '发送区已折叠';

  @override
  String sendBarLoopingStopBadge(int ms) {
    return '循环中 ${ms}ms · 停止';
  }

  @override
  String sendBarTransferringBytes(String bytes) {
    return '传输中 $bytes';
  }

  @override
  String sendBarTransferringPercent(int percent) {
    return '传输中 $percent%';
  }

  @override
  String get sendBarExpandTooltip => '展开发送区';

  @override
  String get sendBarActionReceiveFile => '接收文件';

  @override
  String get sendBarActionRunProtocol => '执行协议';

  @override
  String get sendBarStopCurrentTransferTooltip => '停止当前文件传输';

  @override
  String get sendBarConnectFirstTooltip => '请先连接接口';

  @override
  String get sendBarNoProtocolTooltip => '协议库中暂无可用协议';

  @override
  String get sendBarSelectReceivePathFirst => '请先选择接收路径';

  @override
  String get sendBarSelectSendFileFirst => '请先选择待发送文件';

  @override
  String sendBarStartTransferTooltip(String action) {
    return '开始$action';
  }

  @override
  String get sendBarOpenInputDialogTooltip => '打开发送输入框';

  @override
  String get sendBarCollapseTooltip => '折叠发送区';

  @override
  String get sendBarBuildFrameTitle => '按解析协议构帧';

  @override
  String get sendBarParserProtocolLabel => '解析协议';

  @override
  String get sendBarMessageTypeLabel => '消息类型';

  @override
  String sendBarBuildFrameError(String error) {
    return '构帧错误：$error';
  }

  @override
  String sendBarBuildFramePreview(int bytes, String hex) {
    return '预览 (${bytes}B)：$hex';
  }

  @override
  String get sendBarFillInputButton => '填入发送框';

  @override
  String get sendBarDirectSendButton => '直接发送';

  @override
  String get commFramingRaw => '原始块';

  @override
  String get commFramingTimeout => '超时断帧';

  @override
  String get commFramingNewline => '按换行断行';

  @override
  String get commFramingProtocol => '协议解析';

  @override
  String get commExportJsonl => 'JSONL 原始记录 (.jsonl)';

  @override
  String get commExportText => '可读文本日志 (.txt)';

  @override
  String get commExportBinaryAll => '原始二进制 (.bin 全部)';

  @override
  String get commExportBinaryRx => '原始二进制 (.bin 仅 RX)';

  @override
  String get commSendModeData => '数据发送';

  @override
  String get commSendModeFileTransfer => '文件传输';

  @override
  String get commChecksumNone => '无校验';

  @override
  String get qcBatchLoopOnce => '单次执行';

  @override
  String get qcBatchLoopInfinite => '无限循环';

  @override
  String get commSearchKindRegex => '正则';

  @override
  String get commSearchDirRxOnly => '仅 RX';

  @override
  String get commSearchDirTxOnly => '仅 TX';

  @override
  String get trafficExportFilterHtml => 'HTML 网页';

  @override
  String get trafficExportFilterPng => 'PNG 图片';

  @override
  String get trafficExportFilterCsv => 'CSV 表格';
}
