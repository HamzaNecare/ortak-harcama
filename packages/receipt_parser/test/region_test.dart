import 'package:receipt_parser/receipt_parser.dart';
import 'package:test/test.dart';

OcrLine line(String text, double left, double top, double right, double bottom, [double? angle]) =>
    OcrLine(text: text, left: left, top: top, right: right, bottom: bottom, angle: angle);

void main() {
  test('yan çekilmiş fişte yön ve alan bulunur, kısa parçalar sayılmaz', () {
    final r = textRegion([
      line('ÖRNEK MARKET', 900, 100, 940, 700, 89.5),
      line('SÜT 1 L *34,50', 800, 100, 840, 700, 90.5),
      line('TOPLAM *34,50', 700, 120, 740, 690, 91),
      line('F5', 5, 5, 30, 30, 0), // fişin yanındaki klavye tuşu
    ])!;
    expect(r.angle, 90.5);
    expect([r.left, r.top, r.right, r.bottom], [700, 100, 940, 700]);
    expect(r.toJson().keys, ['left', 'top', 'right', 'bottom', 'angle']);
  });

  test('açı −180 ile 180 arasında kalır', () {
    OcrLine at(double a) => line('ÖRNEK MARKET', 0, 0, 100, 20, a);
    expect(textRegion([at(-90)])!.angle, -90);
    expect(textRegion([at(-3)])!.angle, -3);
    expect(textRegion([at(179), at(180), at(-179)])!.angle.abs(), 180);
  });

  test('yön bilgisi yoksa null', () {
    expect(textRegion([]), isNull);
    expect(textRegion([line('ÖRNEK MARKET', 0, 0, 100, 20)]), isNull);
  });
}
