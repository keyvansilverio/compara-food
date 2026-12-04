import 'package:intl/intl.dart';

final _brlFormatter = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

String formatBrlFromCents(int cents) {
  return _brlFormatter.format(cents / 100.0);
}
