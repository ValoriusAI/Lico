import 'dart:typed_data';

/// Bounded retention for one append-only JSON-lines file.
///
/// [current] is the file's existing bytes and [incoming] the encoded line(s)
/// about to be appended. The result keeps the newest complete lines and never
/// exceeds [maxBytes]. A line is only cut when [incoming] alone is already at
/// or above the bound, in which case the newest bytes of that line are
/// retained.
///
/// Uses [Uint8List] / [BytesBuilder] so large log tails never allocate boxed
/// `List<int>` element arrays.
List<int> retainJsonLinesTail(
  List<int> current,
  List<int> incoming,
  int maxBytes,
) {
  if (incoming.length >= maxBytes) {
    final slice = incoming is Uint8List
        ? Uint8List.sublistView(incoming, incoming.length - maxBytes)
        : Uint8List.fromList(incoming.sublist(incoming.length - maxBytes));
    // If incoming contains multiple lines, advance past the first partial line
    // so only complete newest JSON lines remain.
    var start = 0;
    while (start < slice.length && slice[start] != 10) {
      start += 1;
    }
    if (start < slice.length - 1 && slice[start] == 10) {
      return Uint8List.sublistView(slice, start + 1);
    }
    return slice;
  }
  final totalLength = current.length + incoming.length;
  if (totalLength <= maxBytes) {
    final builder = BytesBuilder(copy: false)
      ..add(current)
      ..add(incoming);
    return builder.takeBytes();
  }
  final builder = BytesBuilder(copy: false)
    ..add(current)
    ..add(incoming);
  final combined = builder.takeBytes();
  final overflow = combined.length - maxBytes;
  var start = overflow;
  while (start < combined.length && combined[start] != 10) {
    start += 1;
  }
  if (start < combined.length && combined[start] == 10) {
    start += 1;
  }
  return Uint8List.sublistView(combined, start);
}
