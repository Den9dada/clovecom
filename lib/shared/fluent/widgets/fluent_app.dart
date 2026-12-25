/// 纯 `WidgetsApp` 实现的 Fluent 2 应用根壳（零 `MaterialApp` / `material_ui` 依赖）。
library;

import 'package:flutter/widgets.dart';

import '../layout/fluent_scroll.dart';
import '../layout/responsive.dart';
import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';
import 'fluent_toast.dart';

/// 应用根组件：挂载 [FluentTheme]、默认排版/图标样式、[FluentScrollBehavior]、
/// [FluentToastHost] 与 [ResponsiveScope]，切换主题零动画开销。
class FluentApp extends StatelessWidget {
  const FluentApp({
    super.key,
    this.title = '',
    this.theme,
    this.home,
    this.builder,
    this.navigatorKey,
    this.mountToastHost = true,
    this.showDebugBanner = false,
  });

  final String title;
  final FluentThemeData? theme;
  final Widget? home;
  final TransitionBuilder? builder;
  final GlobalKey<NavigatorState>? navigatorKey;
  final bool mountToastHost;
  final bool showDebugBanner;

  @override
  Widget build(BuildContext context) {
    final data = theme ?? FluentThemeData.fallbackLight;
    final tokens = data.tokens;
    final defaultTextStyle = fluentText(
      size: FluentFontSizes.bodyMd,
      color: tokens.textPrimary,
    );

    return FluentTheme(
      data: data,
      child: DefaultTextStyle(
        style: defaultTextStyle,
        child: IconTheme(
          data: IconThemeData(size: 16, color: tokens.textSecondary),
          child: ScrollConfiguration(
            behavior: const FluentScrollBehavior(),
            child: WidgetsApp(
              title: title,
              navigatorKey: navigatorKey,
              color: tokens.accentPrimary,
              textStyle: defaultTextStyle,
              debugShowCheckedModeBanner: showDebugBanner,
              localizationsDelegates: const [
                DefaultWidgetsLocalizations.delegate,
              ],
              pageRouteBuilder: <T>(
                RouteSettings settings,
                WidgetBuilder pageBuilder,
              ) => PageRouteBuilder<T>(
                settings: settings,
                transitionDuration: const Duration(milliseconds: 120),
                reverseTransitionDuration: const Duration(milliseconds: 90),
                pageBuilder: (context, animation, secondaryAnimation) =>
                    pageBuilder(context),
                transitionsBuilder:
                    (context, animation, secondaryAnimation, child) =>
                        FadeTransition(opacity: animation, child: child),
              ),
              builder: (context, child) {
                Widget content = child ?? const SizedBox.shrink();
                if (builder != null) {
                  content = builder!(context, content);
                }
                content = ResponsiveScope(child: content);
                if (mountToastHost) {
                  content = FluentToastHost(
                    key: FluentToastHostState.rootKey,
                    child: content,
                  );
                }
                return content;
              },
              home: home,
            ),
          ),
        ),
      ),
    );
  }
}
