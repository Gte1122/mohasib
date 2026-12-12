import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/notify.dart';
import 'package:mohasib/services.dart';

void main() {
  test('builds WhatsApp and SMS links', () {
    expect(noticeUri('+967 771-234-567', 'whatsapp', 'a b').toString(), 'https://wa.me/967771234567?text=a%20b');
    expect(noticeUri('00967771234567', null, 'x').path, '/967771234567');
    expect(noticeUri('771234567', 'sms', 'a b').toString(), 'sms:771234567?body=a%20b');
  });

  test('free quantity moves stock without being charged', () {
    final l = Line(name: 'x', qty: 2, price: 100, factor: 12)..bonus = 1;
    expect(l.total, 200);
    expect(l.stockQty, 36);
  });
}
