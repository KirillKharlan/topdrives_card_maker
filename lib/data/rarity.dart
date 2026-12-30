/// The class that goes with an RQ on the standard, modern and stripes templates.
/// Null when [rq] is not a number.
String? classForRq(String rq) {
  final n = int.tryParse(rq.trim());
  if (n == null) return null;
  if (n <= 19) return 'F';
  if (n <= 29) return 'E';
  if (n <= 39) return 'D';
  if (n <= 49) return 'C';
  if (n <= 64) return 'B';
  if (n <= 79) return 'A';
  return 'S';
}
