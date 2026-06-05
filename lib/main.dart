import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:quran/l10n/app_localizations.dart';
import 'package:quran/providers/app_settings_provider.dart';
import 'package:quran/providers/bookmark_provider.dart';
import 'package:quran/providers/favorites_provider.dart';
import 'package:quran/providers/player_provider.dart';
import 'package:quran/providers/quran_provider.dart';
import 'package:quran/providers/search_provider.dart';
import 'package:quran/screens/bottom_nav_bar_screen.dart';
import 'package:quran/themes/theme.dart';

import 'main_builder.dart';

Future<void> main() async {
  await GetStorage.init('FabrikodQuran');
  WidgetsFlutterBinding.ensureInitialized();
  //debugRepaintRainbowEnabled = false;
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: providers,
      child: Consumer<AppSettingsProvider>(
        builder: (context, appSettingProvider, child) {
          return MaterialApp(
            title: "Fabrikod Qur'an",
            debugShowCheckedModeBanner: false,
            locale: appSettingProvider.appLocale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: MainBuilder.builder,
            localeResolutionCallback:
                appSettingProvider.localeResolutionCallback,
            theme: theme,
            home: const BottomNavBarScreen(),
          );
        },
      ),
    );
  }

  /// Create App Global Providers
  List<SingleChildWidget> get providers {
    return [
      ChangeNotifierProvider(create: (_) => AppSettingsProvider()),
      ChangeNotifierProvider(create: (_) => QuranProvider(), lazy: false),
      ChangeNotifierProvider(create: (_) => PlayerProvider()),
      ChangeNotifierProvider(create: (_) => FavoritesProvider()),
      ChangeNotifierProvider(create: (_) => BookmarkProvider()),
      ChangeNotifierProvider(create: (context) => SearchProvider(context)),
    ];
  }
}
