import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'app_assets.dart';

/// The drawn symbol of a currency when the pack has one (Saudi riyal, Omani riyal, UAE dirham).
class CurrencyMark {
  CurrencyMark._();

  static const _svg = {
    'ريال سعودي': AppAssets.saudiRiyalSymbol,
    'سعودي': AppAssets.saudiRiyalSymbol,
    'ريال عماني': AppAssets.omanRiyalSymbol,
    'عماني': AppAssets.omanRiyalSymbol,
    'درهم إماراتي': AppAssets.uaeDirhamSymbol,
    'درهم': AppAssets.uaeDirhamSymbol,
  };

  static bool has(String currency) => _svg.containsKey(currency);

  /// The symbol, or null when the currency has none (the caller then writes its text).
  static Widget? of(String currency, {double size = 12, Color color = Colors.white}) {
    final path = _svg[currency];
    return path == null ? null : SvgPicture.asset(path, height: size, colorFilter: ColorFilter.mode(color, BlendMode.srcIn));
  }
}
