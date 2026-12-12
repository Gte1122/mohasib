/// Duplicate rules for the Excel/CSV import, kept free of Flutter so they can be tested.
class ImportItem {
  final Map<String, String> data; // column key -> cell text
  String name, barcode;
  List<Map<String, Object?>> found = []; // saved products or earlier file rows that clash
  String action = 'add'; // add | skip | replace | merge | edit
  ImportItem(this.data)
      : name = (data['name'] ?? '').trim(),
        barcode = (data['barcode'] ?? '').trim();

  /// Replace and merge need exactly one saved product to write into.
  bool get canUpdate => found.length == 1 && found.first['_id'] != null;
}

List<Map<String, Object?>> clashes(String name, String barcode, Iterable<Map<String, Object?>> all) =>
    [for (final p in all) if (p['name'] == name || (barcode.isNotEmpty && p['barcode'] == barcode)) p];

/// Fills [ImportItem.found]; clashing items start as "skip".
void markDuplicates(List<ImportItem> items, List<Map<String, Object?>> saved) {
  final earlier = <Map<String, Object?>>[];
  for (final i in items) {
    i.found = [...clashes(i.name, i.barcode, saved), ...clashes(i.name, i.barcode, earlier)];
    if (i.found.isNotEmpty) i.action = 'skip';
    earlier.add({'name': i.name, 'barcode': i.barcode});
  }
}

/// Null when every renamed item is now unique and no saved product is written twice.
String? checkChoices(List<ImportItem> items, List<Map<String, Object?>> saved) {
  final taken = [
    ...saved,
    for (final i in items)
      if (i.action == 'add') {'name': i.name, 'barcode': i.barcode},
  ];
  final updated = <Object?>{};
  for (final i in items) {
    if (i.action == 'edit') {
      if (i.name.isEmpty) return 'يوجد صنف بدون اسم';
      if (clashes(i.name, i.barcode, taken).isNotEmpty) return 'الاسم أو الرقم ما زال مكررًا: ${i.name}';
      taken.add({'name': i.name, 'barcode': i.barcode});
    } else if ((i.action == 'replace' || i.action == 'merge') && !updated.add(i.found.first['_id'])) {
      return 'الصنف "${i.found.first['name']}" مختار للتحديث أكثر من مرة';
    }
  }
  return null;
}
