const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String two(int n) => n.toString().padLeft(2, '0');

String rupiah(int value) {
  final s = value.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${value < 0 ? '-' : ''}Rp$b';
}

/// Ringkas untuk label grafik: 950rb, 1,2jt.
String rupiahShort(int v) {
  if (v >= 1000000) {
    return '${(v / 1000000).toStringAsFixed(1).replaceAll('.', ',')}jt';
  }
  if (v >= 1000) return '${(v / 1000).round()}rb';
  return '$v';
}

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';
String fullDate(DateTime d) => '${shortDate(d)} ${d.year}';
String clock(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String dateTime(DateTime d) => '${shortDate(d)}, ${clock(d)}';

String ago(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inMinutes < 1) return 'Baru saja';
  if (d.inHours < 1) return '${d.inMinutes} menit lalu';
  if (d.inDays < 1) return '${d.inHours} jam lalu';
  if (d.inDays == 1) return 'Kemarin';
  return shortDate(at);
}

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
