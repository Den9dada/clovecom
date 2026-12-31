import 'dart:collection';
import 'dart:math' as math;

/// 持久化工作区的停靠偏好，窄窗浮层和专注模式是临时状态。
class SessionWorkspaceLayout {
  const SessionWorkspaceLayout({
    this.sidebarWidth = defaultSidebarWidth,
    this.sidebarExpanded = true,
    this.sidebarWeights = const [],
  });

  static const defaultSidebarWidth = 268.0;
  static const minSidebarWidth = 170.0;
  static const maxSidebarWidth = 480.0;

  final double sidebarWidth;
  final bool sidebarExpanded;

  /// 右侧边栏内部多面板纵向拆分权重（空列表表示未自定义，由边栏按默认均分）。
  final List<double> sidebarWeights;

  static SessionWorkspaceLayout fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return const SessionWorkspaceLayout();
    final width = value['sidebarWidth'];
    final rawWeights = value['sidebarWeights'];
    final weights = <double>[];
    if (rawWeights is List) {
      for (final item in rawWeights) {
        if (item is num && item.isFinite && item > 0) {
          weights.add(item.toDouble());
        }
      }
    }
    return SessionWorkspaceLayout(
      sidebarWidth: width is num && width.isFinite
          ? width.toDouble().clamp(minSidebarWidth, maxSidebarWidth)
          : defaultSidebarWidth,
      sidebarExpanded: value['sidebarExpanded'] != false,
      sidebarWeights: List.unmodifiable(weights),
    );
  }

  SessionWorkspaceLayout copyWith({
    double? sidebarWidth,
    bool? sidebarExpanded,
    List<double>? sidebarWeights,
  }) => SessionWorkspaceLayout(
    sidebarWidth: sidebarWidth ?? this.sidebarWidth,
    sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
    sidebarWeights: sidebarWeights == null
        ? this.sidebarWeights
        : List.unmodifiable(sidebarWeights),
  );

  Map<String, Object?> toJson() => {
    'sidebarWidth': sidebarWidth,
    'sidebarExpanded': sidebarExpanded,
    if (sidebarWeights.isNotEmpty) 'sidebarWeights': sidebarWeights,
  };
}

/// 树的叶节点是会话组，分支保存拆分方向、比例与递归最小尺寸几何求解能力。
sealed class SessionLayout {
  /// 单个会话组窗格的最小可读尺寸（与工具栏紧凑态对齐）。
  static const double minPaneWidth = 360.0;
  static const double minPaneHeight = 180.0;

  /// 会话组之间的分隔条厚度。
  static const double dividerThickness = 6.0;

  Iterable<SessionGroup> get groups;
  Map<String, Object?> toJson();

  /// 递归计算本子树在指定轴向上所需的最小像素尺寸。
  ///
  /// - 同向串联拆分：累加两棵子树的最小尺寸与分隔条厚度；
  /// - 正交并联拆分：取两棵子树最小尺寸的最大值。
  double minExtent({required bool horizontal});

  /// 查找包含 [sessionId] 的所属会话组。
  SessionGroup? groupOf(String sessionId) {
    for (final group in groups) {
      if (group.tabs.contains(sessionId)) return group;
    }
    return null;
  }

  static SessionLayout? fromJson(Object? value, [int depth = 0]) {
    if (value == null) return null;
    if (value is! Map<String, dynamic> || depth > 64) {
      throw const FormatException('无效的会话布局节点');
    }
    if (value.containsKey('first') || value.containsKey('second')) {
      final first = fromJson(value['first'], depth + 1);
      final second = fromJson(value['second'], depth + 1);
      final ratio = value['ratio'];
      if (first == null || second == null) {
        throw const FormatException('会话拆分布局缺少子节点');
      }
      return SessionSplit(
        first,
        second,
        horizontal: value['horizontal'] == true,
        ratio: ratio is num && ratio.isFinite
            ? ratio.toDouble().clamp(0.1, 0.9)
            : 0.5,
      );
    }
    final tabs = value['tabs'];
    if (tabs is! List || tabs.any((id) => id is! String)) {
      throw const FormatException('无效的会话标签列表');
    }
    final active = value['active'];
    return SessionGroup(tabs.cast<String>(), active is String ? active : null);
  }

  bool _containsSplit(SessionSplit target) => switch (this) {
    SessionGroup() => false,
    final SessionSplit node =>
      identical(node, target) ||
          node.first._containsSplit(target) ||
          node.second._containsSplit(target),
  };

  SessionLayout _replace(SessionLayout target, SessionLayout replacement) {
    if (identical(this, target)) return replacement;
    if (this case final SessionSplit split) {
      split._first = split.first._replace(target, replacement);
      split._second = split.second._replace(target, replacement);
    }
    return this;
  }

  SessionLayout? _pruneEmpty() {
    return switch (this) {
      SessionGroup(:final tabs) => tabs.isEmpty ? null : this,
      final SessionSplit split => split._prune(),
    };
  }

  SessionGroup? neighbor(SessionGroup group) {
    if (this is! SessionSplit) return null;
    final split = this as SessionSplit;
    if (split.first.groups.contains(group)) {
      return split.first.neighbor(group) ?? split.second.groups.first;
    }
    if (split.second.groups.contains(group)) {
      return split.second.neighbor(group) ?? split.first.groups.last;
    }
    return null;
  }

  /// 判断 [source] 是否已经沿 [drop] 对应的同向拆分链直接紧邻在 [target] 该侧。
  bool isAdjacentInDirection(
    SessionGroup source,
    SessionGroup target,
    SessionDrop drop,
  ) {
    if (drop == SessionDrop.tabs || identical(source, target)) return false;
    final horizontal = drop._horizontal;
    final before = drop._before;
    final lca = _lowestCommonAncestor(source, target);
    if (lca == null || lca.horizontal != horizontal) return false;
    final sourceBranch = before ? lca.first : lca.second;
    final targetBranch = before ? lca.second : lca.first;
    return identical(
          _edgeLeaf(sourceBranch, horizontal: horizontal, takeFirst: !before),
          source,
        ) &&
        identical(
          _edgeLeaf(targetBranch, horizontal: horizontal, takeFirst: before),
          target,
        );
  }

  SessionSplit? _lowestCommonAncestor(SessionGroup a, SessionGroup b) {
    if (this is! SessionSplit) return null;
    final split = this as SessionSplit;
    final aInFirst = split.first.groups.contains(a);
    final bInFirst = split.first.groups.contains(b);
    final aInSecond = split.second.groups.contains(a);
    final bInSecond = split.second.groups.contains(b);
    if ((aInFirst && bInSecond) || (aInSecond && bInFirst)) return split;
    if (aInFirst && bInFirst) {
      return split.first is SessionSplit
          ? (split.first as SessionSplit)._lowestCommonAncestor(a, b)
          : null;
    }
    if (aInSecond && bInSecond) {
      return split.second is SessionSplit
          ? (split.second as SessionSplit)._lowestCommonAncestor(a, b)
          : null;
    }
    return null;
  }

  static SessionGroup? _edgeLeaf(
    SessionLayout node, {
    required bool horizontal,
    required bool takeFirst,
  }) {
    var current = node;
    while (current is SessionSplit) {
      if (current.horizontal != horizontal) return null;
      current = takeFirst ? current.first : current.second;
    }
    return current as SessionGroup;
  }
}

class SessionGroup extends SessionLayout {
  SessionGroup([Iterable<String> tabs = const [], String? selection])
    : _tabs = tabs.toSet().toList() {
    _active = this.tabs.contains(selection) ? selection : this.tabs.firstOrNull;
  }

  final List<String> _tabs;
  late final List<String> tabs = UnmodifiableListView(_tabs);
  String? _active;
  String? get active => _active;

  void _add(String id) {
    _tabs.add(id);
    _active = id;
  }

  void _remove(String id) {
    final index = tabs.indexOf(id);
    if (index == -1) return;
    _tabs.removeAt(index);
    if (active == id) {
      _active = tabs.isEmpty ? null : tabs[index.clamp(0, tabs.length - 1)];
    }
  }

  @override
  double minExtent({required bool horizontal}) =>
      horizontal ? SessionLayout.minPaneWidth : SessionLayout.minPaneHeight;

  @override
  Iterable<SessionGroup> get groups => [this];

  @override
  Map<String, Object?> toJson() => {'tabs': tabs.toList(), 'active': active};
}

class SessionSplit extends SessionLayout {
  SessionSplit(
    this._first,
    this._second, {
    required this.horizontal,
    double ratio = 0.5,
  }) : _ratio = ratio.isFinite ? ratio.clamp(0.1, 0.9) : 0.5;

  SessionLayout _first, _second;
  SessionLayout get first => _first;
  SessionLayout get second => _second;
  final bool horizontal;
  double _ratio;
  double get ratio => _ratio;

  @override
  double minExtent({required bool horizontal}) {
    final a = first.minExtent(horizontal: horizontal);
    final b = second.minExtent(horizontal: horizontal);
    if (this.horizontal == horizontal) {
      return a + SessionLayout.dividerThickness + b;
    }
    return math.max(a, b);
  }

  /// 计算当前可用主轴长度 [availableExtent]（已扣除分隔条厚度）下允许的比例区间。
  ///
  /// - 空间充足时：按两棵子树各自的递归 [minExtent] 严格钳位，防止嵌套分屏被压碎；
  /// - 空间不足时：按两棵子树最小需求权重柔性分配，避免布局溢出且允许小幅微调。
  ({double minRatio, double maxRatio}) ratioBoundsFor(double availableExtent) {
    if (!availableExtent.isFinite || availableExtent <= 0) {
      return (minRatio: 0.5, maxRatio: 0.5);
    }
    final firstMin = first.minExtent(horizontal: horizontal);
    final secondMin = second.minExtent(horizontal: horizontal);
    final requiredTotal = firstMin + secondMin;
    if (requiredTotal <= availableExtent) {
      final minR = (firstMin / availableExtent).clamp(0.1, 0.9).toDouble();
      final maxR = (1.0 - secondMin / availableExtent)
          .clamp(minR, 0.9)
          .toDouble();
      return (minRatio: minR, maxRatio: maxR);
    }
    // 柔性降级：按子树最小需求比例等比缩减下限，保留 20% 弹性避免死锁
    final ideal = (firstMin / requiredTotal).clamp(0.1, 0.9).toDouble();
    final minR = (ideal * 0.8).clamp(0.1, ideal).toDouble();
    final maxR = (1.0 - (1.0 - ideal) * 0.8).clamp(ideal, 0.9).toDouble();
    return (minRatio: minR, maxRatio: maxR);
  }

  /// 返回在 [availableExtent] 下满足递归最小尺寸约束的有效比例。
  double clampedRatioFor(double availableExtent, {double? candidate}) {
    final bounds = ratioBoundsFor(availableExtent);
    final target = candidate ?? ratio;
    if (!target.isFinite) return bounds.minRatio;
    return target.clamp(bounds.minRatio, bounds.maxRatio).toDouble();
  }

  /// 将分隔条像素增量 [delta] 1:1 映射为合法的目标比例。
  double applyResizeDelta(
    double availableExtent,
    double delta, {
    double? currentRatio,
  }) {
    if (!availableExtent.isFinite || availableExtent <= 0) {
      return clampedRatioFor(availableExtent, candidate: currentRatio);
    }
    final bounds = ratioBoundsFor(availableExtent);
    final base = (currentRatio ?? ratio).clamp(
      bounds.minRatio,
      bounds.maxRatio,
    );
    return (base + delta / availableExtent)
        .clamp(bounds.minRatio, bounds.maxRatio)
        .toDouble();
  }

  SessionLayout? _prune() {
    final left = first._pruneEmpty();
    final right = second._pruneEmpty();
    if (left == null || right == null) return left ?? right;
    _first = left;
    _second = right;
    return this;
  }

  @override
  Iterable<SessionGroup> get groups sync* {
    yield* first.groups;
    yield* second.groups;
  }

  @override
  Map<String, Object?> toJson() => {
    'first': first.toJson(),
    'second': second.toJson(),
    'horizontal': horizontal,
    'ratio': ratio,
  };
}

/// 独占会话组布局的写入。预览只检查当前树，提交时重新检查，
/// 校验完成后同步修改原有节点，不在中途通知视图。
class SessionGroupLayout {
  SessionLayout _root = SessionGroup();
  SessionLayout get root => _root;

  void restore(Object? value) {
    _root = SessionLayout.fromJson(value) ?? SessionGroup();
  }

  Set<String> retainConnections(bool Function(String) exists) {
    final restored = <String>{};
    for (final group in root.groups) {
      for (final id in group.tabs.toList()) {
        if (!exists(id) || !restored.add(id)) group._remove(id);
      }
    }
    _normalize();
    return restored;
  }

  void _normalize() => _root = root._pruneEmpty() ?? SessionGroup();

  bool attach(SessionGroup group, String id) {
    if (!root.groups.contains(group) || root.groupOf(id) != null) return false;
    group._add(id);
    return true;
  }

  bool activate(SessionGroup group, String id) {
    if (!group.tabs.contains(id) || !root.groups.contains(group)) return false;
    group._active = id;
    return true;
  }

  SessionGroup? detach(String id) {
    final owner = root.groupOf(id);
    if (owner == null) return null;
    owner._remove(id);
    _normalize();
    return owner;
  }

  SessionGroup? _source(String id, SessionGroup target, SessionDrop? drop) {
    if (!root.groups.contains(target)) return null;
    final source = root.groupOf(id);
    if (source == null) return null;
    if (source == target) {
      if (drop == SessionDrop.tabs) return source;
      if (source.tabs.length == 1) return null;
    }
    if (drop != null &&
        source.tabs.length == 1 &&
        root.isAdjacentInDirection(source, target, drop)) {
      return null;
    }
    return source;
  }

  bool canDrop(String id, SessionGroup target, SessionDrop? drop) {
    final source = _source(id, target, drop);
    return source != null && !(source == target && drop == SessionDrop.tabs);
  }

  SessionMove move(String id, SessionGroup target, SessionDrop drop) {
    final source = _source(id, target, drop);
    if (source == null) return SessionMove.rejected;
    if (source == target && drop == SessionDrop.tabs) {
      return SessionMove.activate;
    }
    source._remove(id);
    if (drop == SessionDrop.tabs) {
      target._add(id);
    } else {
      final group = SessionGroup([id]);
      _root = root._replace(
        target,
        SessionSplit(
          drop._before ? group : target,
          drop._before ? target : group,
          horizontal: drop._horizontal,
        ),
      );
    }
    _normalize();
    return SessionMove.moved;
  }

  SessionGroup? merge(SessionGroup group) {
    final target = root.neighbor(group);
    if (target == null) return null;
    final active = group.active;
    target._tabs.addAll(group.tabs);
    target._active = active ?? target.active;
    group._tabs.clear();
    group._active = null;
    _normalize();
    return target;
  }

  bool resize(SessionSplit split, double ratio) {
    if (!ratio.isFinite || !root._containsSplit(split)) return false;
    final next = ratio.clamp(0.1, 0.9);
    if (split.ratio == next) return false;
    split._ratio = next;
    return true;
  }
}

enum SessionMove { rejected, activate, moved }

enum SessionDrop {
  tabs,
  left,
  right,
  top,
  bottom;

  bool get _before => this == left || this == top;
  bool get _horizontal => this == left || this == right;
}
