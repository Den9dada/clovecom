/// 持久化工作区的停靠偏好，窄窗浮层和专注模式是临时状态。
class SessionWorkspaceLayout {
  const SessionWorkspaceLayout({
    this.sidebarWidth = defaultSidebarWidth,
    this.sidebarExpanded = true,
  });

  static const defaultSidebarWidth = 248.0;
  static const minSidebarWidth = 170.0;
  static const maxSidebarWidth = 480.0;

  final double sidebarWidth;
  final bool sidebarExpanded;

  static SessionWorkspaceLayout fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return const SessionWorkspaceLayout();
    final width = value['sidebarWidth'];
    return SessionWorkspaceLayout(
      sidebarWidth: width is num && width.isFinite
          ? width.toDouble().clamp(minSidebarWidth, maxSidebarWidth)
          : defaultSidebarWidth,
      sidebarExpanded: value['sidebarExpanded'] != false,
    );
  }

  Map<String, Object?> toJson() => {
    'sidebarWidth': sidebarWidth,
    'sidebarExpanded': sidebarExpanded,
  };
}

/// 树的叶节点是会话组，分支保存拆分方向与比例。
sealed class SessionLayout {
  Iterable<SessionGroup> get groups;
  Map<String, Object?> toJson();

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
        ratio: ratio is num ? ratio.toDouble().clamp(0.1, 0.9) : 0.5,
      );
    }
    final tabs = value['tabs'];
    if (tabs is! List || tabs.any((id) => id is! String)) {
      throw const FormatException('无效的会话标签列表');
    }
    final active = value['active'];
    return SessionGroup(
      tabs.cast<String>(),
      active is String ? active : null,
    );
  }

  SessionLayout replace(SessionLayout target, SessionLayout replacement) {
    if (identical(this, target)) return replacement;
    if (this case final SessionSplit split) {
      split.first = split.first.replace(target, replacement);
      split.second = split.second.replace(target, replacement);
    }
    return this;
  }

  SessionLayout? pruneEmpty() {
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
    final horizontal = drop == SessionDrop.left || drop == SessionDrop.right;
    final before = drop == SessionDrop.left || drop == SessionDrop.top;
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
    : tabs = tabs.toList() {
    active = this.tabs.contains(selection) ? selection : this.tabs.firstOrNull;
  }

  final List<String> tabs;
  String? active;

  void add(String id) {
    tabs.add(id);
    active = id;
  }

  void remove(String id) {
    final index = tabs.indexOf(id);
    if (index == -1) return;
    tabs.removeAt(index);
    if (active == id) {
      active = tabs.isEmpty ? null : tabs[index.clamp(0, tabs.length - 1)];
    }
  }

  @override
  Iterable<SessionGroup> get groups => [this];

  @override
  Map<String, Object?> toJson() => {'tabs': tabs, 'active': active};
}

class SessionSplit extends SessionLayout {
  SessionSplit(
    this.first,
    this.second, {
    required this.horizontal,
    this.ratio = 0.5,
  });
  SessionLayout first, second;
  final bool horizontal;
  double ratio;

  SessionLayout? _prune() {
    final left = first.pruneEmpty();
    final right = second.pruneEmpty();
    if (left == null || right == null) return left ?? right;
    first = left;
    second = right;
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

enum SessionDrop { tabs, left, right, top, bottom }
