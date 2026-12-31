import 'package:material_ui/material_ui.dart';

/// Filters [candidates] (ordered newest-first) against what the user typed.
///
/// Matching is case-insensitive and ignores leading/trailing spaces. Prefix
/// matches rank before substring matches; within each group the newest-first
/// order of [candidates] is preserved. An exact match is dropped since there
/// is nothing left to complete. Returns at most [limit] values.
List<String> filterSuggestions(
  List<String> candidates,
  String query, {
  int limit = 5,
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final prefix = <String>[];
  final contains = <String>[];
  final seen = <String>{};
  for (final raw in candidates) {
    final value = raw.trim();
    if (value.isEmpty) continue;
    final lower = value.toLowerCase();
    if (lower == q || !seen.add(lower)) continue;
    if (lower.startsWith(q)) {
      prefix.add(value);
      if (prefix.length >= limit) break;
    } else if (lower.contains(q)) {
      contains.add(value);
    }
  }
  return [...prefix, ...contains].take(limit).toList();
}

/// A [TextFormField] with a floating suggestions panel anchored below it.
///
/// The panel lives in the [Overlay], so it never changes the form layout; it
/// follows the field while scrolling. Suggestions appear as soon as the field
/// has focus and at least one character, hide when nothing matches, and
/// tapping one fills the field.
class SuggestionField extends StatefulWidget {
  final TextEditingController controller;
  final List<String> suggestions;
  final InputDecoration decoration;
  final TextCapitalization textCapitalization;
  final TextInputAction textInputAction;
  final int? maxLength;
  final String? Function(String?)? validator;

  const SuggestionField({
    super.key,
    required this.controller,
    required this.suggestions,
    required this.decoration,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction = TextInputAction.next,
    this.maxLength,
    this.validator,
  });

  @override
  State<SuggestionField> createState() => _SuggestionFieldState();
}

class _SuggestionFieldState extends State<SuggestionField> {
  final FocusNode _focusNode = FocusNode();
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;
  List<String> _matches = const [];
  double _fieldWidth = 0;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant SuggestionField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.suggestions != widget.suggestions) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateOverlay();
      });
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _removeOverlay();
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    _updateOverlay();
    if (mounted) setState(() {});
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
  }

  void _updateOverlay() {
    if (!mounted) return;
    final matches = _focusNode.hasFocus
        ? filterSuggestions(widget.suggestions, widget.controller.text)
        : const <String>[];
    if (matches.isEmpty || _fieldWidth <= 0) {
      _matches = const [];
      _removeOverlay();
      return;
    }
    _matches = matches;
    if (_entry == null) {
      _entry = OverlayEntry(builder: _buildPanel);
      Overlay.of(context).insert(_entry!);
    } else {
      _entry!.markNeedsBuild();
    }
  }

  void _select(String value) {
    widget.controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _focusNode.unfocus();
    _removeOverlay();
    if (mounted) setState(() {});
  }

  Widget _buildPanel(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomLeft,
      followerAnchor: Alignment.topLeft,
      // The field's anchor sits below its counter/error line, so pull the
      // panel up to hug the input box.
      offset: const Offset(0, -20),
      // Overlay entries are laid out with tight screen constraints, so wrap in
      // an Align to loosen them and let the panel shrink to its items.
      child: Align(
        alignment: Alignment.topLeft,
        child: TextFieldTapRegion(
          child: SizedBox(
            width: _fieldWidth,
            child: Material(
              elevation: 3,
              color: Colors.white,
              shadowColor: Colors.black,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final value in _matches)
                    InkWell(
                      onTap: () => _select(value),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyMedium?.copyWith(
                              color: const Color(0xFF1F1F1F),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _fieldWidth = constraints.maxWidth;
        return CompositedTransformTarget(
          link: _link,
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focusNode,
            textCapitalization: widget.textCapitalization,
            textInputAction: widget.textInputAction,
            maxLength: widget.maxLength,
            validator: widget.validator,
            decoration: widget.decoration,
            onChanged: (_) => _updateOverlay(),
          ),
        );
      },
    );
  }
}
