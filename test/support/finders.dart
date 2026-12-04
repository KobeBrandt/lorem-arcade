import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Finds a [Tooltip] whose message is [message] (a String matches exactly,
/// a RegExp must match).
///
/// `find.byTooltip` from flutter_test looks for the Tooltip of Flutter's
/// built-in Material library, which this app no longer uses since it moved
/// to package:material_ui.
Finder byTooltip(Pattern message) => find.byWidgetPredicate(
  (widget) =>
      widget is Tooltip &&
      (message is RegExp
          ? message.hasMatch(widget.message ?? '')
          : widget.message == message),
  description: 'Tooltip "$message"',
);
