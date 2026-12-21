/// CloveCOM 统一 Fluent 2 图标语义映射（基于微软官方 MIT 许可 `fluentui_system_icons`）。
///
/// 全应用内置 TTF 字体，Windows 10 / Windows 11 渲染完全一致，支持 `--tree-shake-icons`。
library;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/widgets.dart';

/// 语义化 Fluent 2 图标集合。
abstract final class FluentAppIcons {
  // --- 窗口与导航壳 ---
  static const IconData menu = FluentIcons.navigation_20_regular;
  static const IconData windowMinimize = FluentIcons.subtract_16_regular;
  static const IconData windowMaximize = FluentIcons.square_16_regular;
  static const IconData windowRestore = FluentIcons.square_multiple_16_regular;
  static const IconData close = FluentIcons.dismiss_16_regular;
  static const IconData theme = FluentIcons.color_20_regular;
  static const IconData themeContrast = FluentIcons.dark_theme_20_regular;
  static const IconData lightMode = FluentIcons.weather_sunny_20_regular;
  static const IconData darkMode = FluentIcons.weather_moon_20_regular;

  // --- 左侧模块导航 ---
  static const IconData navComm = FluentIcons.plug_connected_20_regular;
  static const IconData navCommActive = FluentIcons.plug_connected_20_filled;
  static const IconData navCh34x = FluentIcons.developer_board_20_regular;
  static const IconData navCh34xActive = FluentIcons.developer_board_20_filled;
  static const IconData navToolbox = FluentIcons.toolbox_20_regular;
  static const IconData navToolboxActive = FluentIcons.toolbox_20_filled;
  static const IconData navProtocol = FluentIcons.diagram_20_regular;
  static const IconData navProtocolActive = FluentIcons.diagram_20_filled;
  static const IconData navLua = FluentIcons.code_20_regular;
  static const IconData navLuaActive = FluentIcons.code_20_filled;

  // --- 通用增删改查动作 ---
  static const IconData add = FluentIcons.add_16_regular;
  static const IconData remove = FluentIcons.subtract_16_regular;
  static const IconData delete = FluentIcons.delete_16_regular;
  static const IconData deleteSweep = FluentIcons.broom_16_regular;
  static const IconData edit = FluentIcons.edit_16_regular;
  static const IconData copy = FluentIcons.copy_16_regular;
  static const IconData paste = FluentIcons.clipboard_paste_16_regular;
  static const IconData cut = FluentIcons.cut_16_regular;
  static const IconData selectAll = FluentIcons.select_all_on_16_regular;
  static const IconData save = FluentIcons.save_16_regular;
  static const IconData saveAs = FluentIcons.save_edit_20_regular;
  static const IconData refresh = FluentIcons.arrow_sync_16_regular;
  static const IconData undo = FluentIcons.arrow_undo_16_regular;
  static const IconData redo = FluentIcons.arrow_redo_16_regular;
  static const IconData more = FluentIcons.more_horizontal_16_regular;
  static const IconData moreVertical = FluentIcons.more_vertical_16_regular;
  static const IconData settings = FluentIcons.settings_16_regular;
  static const IconData search = FluentIcons.search_16_regular;
  static const IconData filter = FluentIcons.filter_16_regular;
  static const IconData clear = FluentIcons.dismiss_circle_16_regular;
  static const IconData pin = FluentIcons.pin_16_regular;
  static const IconData pinOff = FluentIcons.pin_off_16_regular;
  static const IconData lock = FluentIcons.lock_closed_16_regular;
  static const IconData unlock = FluentIcons.lock_open_16_regular;

  // --- 文件与导入导出 ---
  static const IconData file = FluentIcons.document_16_regular;
  static const IconData fileText = FluentIcons.document_text_16_regular;
  static const IconData folder = FluentIcons.folder_16_regular;
  static const IconData folderOpen = FluentIcons.folder_open_16_regular;
  static const IconData importFile = FluentIcons.arrow_import_16_regular;
  static const IconData exportFile = FluentIcons.arrow_export_16_regular;
  static const IconData upload = FluentIcons.arrow_upload_16_regular;
  static const IconData download = FluentIcons.arrow_download_16_regular;

  // --- 方向与展开折叠 ---
  static const IconData chevronRight = FluentIcons.chevron_right_16_regular;
  static const IconData chevronLeft = FluentIcons.chevron_left_16_regular;
  static const IconData chevronDown = FluentIcons.chevron_down_16_regular;
  static const IconData chevronUp = FluentIcons.chevron_up_16_regular;
  static const IconData arrowDown = FluentIcons.arrow_down_16_regular;
  static const IconData arrowUp = FluentIcons.arrow_up_16_regular;
  static const IconData arrowRight = FluentIcons.arrow_right_16_regular;
  static const IconData arrowLeft = FluentIcons.arrow_left_16_regular;
  static const IconData dragHandle = FluentIcons.re_order_dots_vertical_16_regular;

  // --- 状态与反馈 ---
  static const IconData check = FluentIcons.checkmark_16_regular;
  static const IconData checkCircle = FluentIcons.checkmark_circle_16_regular;
  static const IconData checkCircleFilled =
      FluentIcons.checkmark_circle_16_filled;
  static const IconData error = FluentIcons.error_circle_16_regular;
  static const IconData errorFilled = FluentIcons.error_circle_16_filled;
  static const IconData warning = FluentIcons.warning_16_regular;
  static const IconData info = FluentIcons.info_16_regular;
  static const IconData circle = FluentIcons.circle_12_filled;
  static const IconData dot = FluentIcons.circle_small_20_filled;

  // --- 通信 / 调试 / 工具 ---
  static const IconData send = FluentIcons.send_16_regular;
  static const IconData play = FluentIcons.play_16_regular;
  static const IconData pause = FluentIcons.pause_16_regular;
  static const IconData stop = FluentIcons.stop_16_regular;
  static const IconData connected = FluentIcons.plug_connected_16_regular;
  static const IconData disconnected = FluentIcons.plug_disconnected_16_regular;
  static const IconData serial = FluentIcons.serial_port_16_regular;
  static const IconData network = FluentIcons.globe_16_regular;
  static const IconData terminal = FluentIcons.window_console_20_regular;
  static const IconData code = FluentIcons.code_16_regular;
  static const IconData schema = FluentIcons.diagram_20_regular;
  static const IconData dataArray = FluentIcons.braces_16_regular;
  static const IconData splitHorizontal =
      FluentIcons.split_horizontal_16_regular;
  static const IconData splitVertical = FluentIcons.split_vertical_16_regular;
  static const IconData maximizePane = FluentIcons.full_screen_maximize_16_regular;
  static const IconData minimizePane = FluentIcons.full_screen_minimize_16_regular;
  static const IconData history = FluentIcons.history_16_regular;
  static const IconData eye = FluentIcons.eye_16_regular;
  static const IconData eyeOff = FluentIcons.eye_off_16_regular;
  static const IconData link = FluentIcons.link_16_regular;
  static const IconData update = FluentIcons.arrow_circle_down_16_regular;
  static const IconData book = FluentIcons.book_open_16_regular;
  static const IconData verified = FluentIcons.shield_checkmark_16_regular;
  static const IconData copyAll = FluentIcons.copy_select_20_regular;
  static const IconData playCircleFilled = FluentIcons.play_circle_16_filled;
  static const IconData firstPage = FluentIcons.arrow_previous_16_regular;
  static const IconData lastPage = FluentIcons.arrow_next_16_regular;
  static const IconData numbers = FluentIcons.number_symbol_16_regular;
  static const IconData ruler = FluentIcons.ruler_16_regular;
  static const IconData clock = FluentIcons.clock_16_regular;
  static const IconData grid = FluentIcons.grid_16_regular;
  static const IconData layers = FluentIcons.layer_20_regular;
  static const IconData list = FluentIcons.text_bullet_list_16_regular;
  static const IconData block = FluentIcons.prohibited_16_regular;
  static const IconData tag = FluentIcons.tag_16_regular;
  static const IconData shapes = FluentIcons.shapes_16_regular;
  static const IconData alignLeft = FluentIcons.text_align_left_16_regular;
  static const IconData alignRight = FluentIcons.text_align_right_16_regular;
  static const IconData height = FluentIcons.arrow_autofit_height_20_regular;
  static const IconData rotateRight =
      FluentIcons.arrow_rotate_clockwise_16_regular;
  static const IconData childArrow = FluentIcons.arrow_enter_16_regular;
  static const IconData inbox = FluentIcons.box_16_regular;

  // --- CH34x / 工具箱 ---
  static const IconData table = FluentIcons.table_16_regular;
  static const IconData documentAdd = FluentIcons.document_add_16_regular;
  static const IconData documentEdit = FluentIcons.document_edit_16_regular;
  static const IconData documentCopy = FluentIcons.document_copy_16_regular;
  static const IconData documentDownload =
      FluentIcons.document_arrow_down_16_regular;
  static const IconData documentUpload =
      FluentIcons.document_arrow_up_16_regular;
  static const IconData folderUpload = FluentIcons.folder_arrow_up_16_regular;
  static const IconData cloudUpload = FluentIcons.cloud_arrow_up_16_regular;
  static const IconData swapHorizontal = FluentIcons.arrow_swap_16_regular;
  static const IconData calculator = FluentIcons.calculator_16_regular;
  static const IconData merge = FluentIcons.merge_16_regular;
  static const IconData memory = FluentIcons.developer_board_16_regular;
  static const IconData radar = FluentIcons.radar_20_regular;
  static const IconData sort = FluentIcons.arrow_sort_16_regular;
  static const IconData storage = FluentIcons.database_16_regular;
  static const IconData keyboard = FluentIcons.keyboard_16_regular;
  static const IconData textFields = FluentIcons.text_t_16_regular;
  static const IconData linkOff = FluentIcons.link_dismiss_16_regular;
  static const IconData map = FluentIcons.map_16_regular;
  static const IconData receipt = FluentIcons.receipt_16_regular;
  static const IconData restore = FluentIcons.arrow_reset_20_regular;
  static const IconData circleOutlined = FluentIcons.circle_16_regular;
  static const IconData checkboxChecked =
      FluentIcons.checkbox_checked_16_regular;
  static const IconData checkboxUnchecked =
      FluentIcons.checkbox_unchecked_16_regular;
  static const IconData checkboxIndeterminate =
      FluentIcons.checkbox_indeterminate_16_regular;
  static const IconData radioChecked = FluentIcons.radio_button_16_filled;
  static const IconData radioUnchecked = FluentIcons.radio_button_16_regular;
  static const IconData tune = FluentIcons.options_16_regular;
  static const IconData hexagon = FluentIcons.cube_16_regular;
  static const IconData input = FluentIcons.arrow_enter_left_20_regular;

  // --- 通信会话 / 终端 ---
  static const IconData bolt = FluentIcons.flash_16_regular;
  static const IconData bookmark = FluentIcons.bookmark_16_regular;
  static const IconData bug = FluentIcons.bug_16_regular;
  static const IconData bugFilled = FluentIcons.bug_16_filled;
  static const IconData cable = FluentIcons.connector_16_regular;
  static const IconData lan = FluentIcons.globe_16_regular;
  static const IconData router = FluentIcons.router_20_regular;
  static const IconData sensors = FluentIcons.wifi_2_20_regular;
  static const IconData usb = FluentIcons.usb_plug_20_regular;
  static const IconData sidebarRight = FluentIcons.panel_right_16_regular;
  static const IconData viewStream = FluentIcons.stream_20_regular;
  static const IconData widgets = FluentIcons.apps_16_regular;
  static const IconData keys = FluentIcons.key_16_regular;
  static const IconData squareFilled = FluentIcons.square_16_filled;
  static const IconData circleFilled = FluentIcons.circle_16_filled;
  static const IconData boardSplit = FluentIcons.board_split_16_regular;
  static const IconData desktop = FluentIcons.desktop_16_regular;
}
