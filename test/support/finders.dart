import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Finders qui connaissent les widgets de material_ui.
extension MaterialUiFinders on CommonFinders {
  /// [CommonFinders.byTooltip] pour le [Tooltip] de material_ui : celui de
  /// flutter_test ne reconnaît que le Tooltip du framework, et rate une
  /// infobulle exclue de la sémantique ou sans message.
  Finder byMaterialTooltip(Pattern message, {bool skipOffstage = true}) {
    return byWidgetPredicate((Widget widget) {
      if (widget is Tooltip) {
        final tooltipMessage =
            widget.message ?? widget.richMessage!.toPlainText();
        if ((widget.excludeFromSemantics ?? false) || tooltipMessage.isEmpty) {
          return message is RegExp
              ? message.hasMatch(tooltipMessage)
              : tooltipMessage == message;
        }
      }
      return widget is RawTooltip &&
          (message is RegExp
              ? message.hasMatch(widget.semanticsTooltip ?? '')
              : widget.semanticsTooltip == message);
    }, skipOffstage: skipOffstage);
  }
}
