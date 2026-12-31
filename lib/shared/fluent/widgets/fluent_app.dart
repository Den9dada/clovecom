/// 纯 `WidgetsApp` 实现的 Fluent 2 应用根壳（零 `MaterialApp` / `material_ui` 依赖）。
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../l10n/l10n.dart';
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
    this.locale,
    this.supportedLocales = AppLocalizations.supportedLocales,
    this.localizationsDelegates,
    this.localeResolutionCallback,
    this.home,
    this.builder,
    this.navigatorKey,
    this.mountToastHost = true,
    this.showDebugBanner = false,
  });

  final String title;
  final FluentThemeData? theme;
  final Locale? locale;
  final Iterable<Locale> supportedLocales;
  final Iterable<LocalizationsDelegate<dynamic>>? localizationsDelegates;
  final LocaleResolutionCallback? localeResolutionCallback;
  final Widget? home;
  final TransitionBuilder? builder;
  final GlobalKey<NavigatorState>? navigatorKey;
  final bool mountToastHost;
  final bool showDebugBanner;

  static const List<LocalizationsDelegate<dynamic>> defaultLocalizationsDelegates = [
    AppLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    DefaultWidgetsLocalizations.delegate,
  ];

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
              locale:
                  locale ??
                  (localeResolutionCallback == null
                      ? const Locale('zh')
                      : null),
              supportedLocales: supportedLocales,
              localeResolutionCallback: localeResolutionCallback,
              localizationsDelegates:
                  localizationsDelegates ?? defaultLocalizationsDelegates,
              pageRouteBuilder: <T>(
                RouteSettings settings,
                WidgetBuilder pageBuilder,
              ) => PageRouteBuilder<T>(
                settings: settings,
                transitionDuration: data.softwareRendering
                    ? Duration.zero
                    : const Duration(milliseconds: 120),
                reverseTransitionDuration: data.softwareRendering
                    ? Duration.zero
                    : const Duration(milliseconds: 90),
                pageBuilder: (context, animation, secondaryAnimation) =>
                    pageBuilder(context),
                transitionsBuilder:
                    (context, animation, secondaryAnimation, child) =>
                        data.softwareRendering
                        ? child
                        : FadeTransition(opacity: animation, child: child),
              ),
              builder: (context, child) {
                final l10n = Localizations.of<AppLocalizations>(
                  context,
                  AppLocalizations,
                );
                if (l10n != null) {
                  AppL10n.update(l10n);
                }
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
                if (data.softwareRendering) {
                  final mq = MediaQuery.maybeOf(context);
                  if (mq != null && !mq.disableAnimations) {
                    content = MediaQuery(
                      data: mq.copyWith(disableAnimations: true),
                      child: content,
                    );
                  }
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
