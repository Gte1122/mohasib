/// The arithmetic of the floating calculator: + - × ÷ %, brackets and decimals.
/// Returns null when the text is not a finished expression or divides by zero.
double? evaluate(String text) {
  var s = text.replaceAll('×', '*').replaceAll('÷', '/');
  // brackets left open are closed, as on a phone calculator
  final open = '('.allMatches(s).length - ')'.allMatches(s).length;
  if (open > 0) s += ')' * open;
  var i = 0;
  bool eat(String c) {
    if (i >= s.length || s[i] != c) return false;
    i++;
    return true;
  }

  late double? Function() sum;
  double? atom() {
    if (eat('-')) {
      final v = atom();
      return v == null ? null : -v;
    }
    double? v;
    if (eat('(')) {
      v = sum();
      if (!eat(')')) return null;
    } else {
      final m = RegExp(r'\d+(\.\d*)?|\.\d+').matchAsPrefix(s, i);
      if (m == null) return null;
      i = m.end;
      v = double.parse(m[0]!);
    }
    while (v != null && eat('%')) {
      v = v / 100;
    }
    return v;
  }

  double? product() {
    var v = atom();
    while (v != null) {
      final divide = eat('/');
      if (!divide && !eat('*')) break;
      final r = atom();
      if (r == null || (divide && r == 0)) return null;
      v = divide ? v / r : v * r;
    }
    return v;
  }

  sum = () {
    var v = product();
    while (v != null) {
      final minus = eat('-');
      if (!minus && !eat('+')) break;
      final r = product();
      if (r == null) return null;
      v = minus ? v - r : v + r;
    }
    return v;
  };

  final v = sum();
  return i == s.length && v != null && v.isFinite ? v : null;
}

/// The result as the display shows it, without float noise or trailing zeros.
String calcText(double v) {
  if (v.abs() >= 1e15) return v.toStringAsFixed(0);
  final t = v.toStringAsFixed(8).replaceFirst(RegExp(r'\.?0+$'), '');
  return t == '-0' ? '0' : t;
}

/// The expression after [key] is pressed.
String calcPress(String text, String key) {
  final s = text == '0' ? '' : text;
  final endsValue = RegExp(r'[\d.)%]$').hasMatch(s);
  const ops = '+-×÷';
  switch (key) {
    case 'C':
      return '0';
    case '⌫':
      return s.length <= 1 ? '0' : s.substring(0, s.length - 1);
    case '=':
      final v = evaluate(s);
      return v == null ? text : calcText(v);
    case '()':
      final open = '('.allMatches(s).length - ')'.allMatches(s).length;
      if (open > 0 && endsValue) return '$s)';
      return endsValue ? '$s×(' : '$s(';
    case '.':
      final number = RegExp(r'[\d.]*$').firstMatch(s)![0]!;
      if (number.contains('.')) return text;
      return number.isEmpty ? '${s}0.' : '$s.';
    case '%':
      return endsValue ? '$s%' : text;
  }
  if (ops.contains(key)) {
    if (s.isEmpty) return key == '-' ? '-' : text;
    // a second operator replaces the first
    if (ops.contains(s[s.length - 1])) return '${s.substring(0, s.length - 1)}$key';
    if (s.endsWith('(') && key != '-') return text;
    return '$s$key';
  }
  return s.endsWith(')') || s.endsWith('%') ? '$s×$key' : '$s$key';
}
