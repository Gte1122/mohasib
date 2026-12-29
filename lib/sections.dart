/// The sections that take the employees tile on the home screen. Only one can be on.
const serviceSections = <String, String>{'maintenance': 'الصيانة', 'rental': 'التأجير', 'tailoring': 'الخياطة'};

/// The section that is on, or null when the employees tile stays.
String? activeSection(bool Function(String key) isOn) {
  for (final k in serviceSections.keys) {
    if (isOn('sec_$k')) return k;
  }
  return null;
}

/// What has to be saved when [key] is switched: the other sections go off either way,
/// so switching one off always brings the employees tile back.
Map<String, bool> sectionChange(String key, bool on) => {
      for (final k in serviceSections.keys) 'sec_$k': k == key && on,
    };

/// Whole days past the delivery date, zero when it is not due yet.
int lateDays(DateTime due, DateTime now) {
  final d = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(due.year, due.month, due.day)).inDays;
  return d < 0 ? 0 : d;
}
