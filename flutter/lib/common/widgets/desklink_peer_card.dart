part of 'peer_card.dart';

// DESKLINK-BRAND: grid cards in the DeskLink style; the upstream menu, selection and
// double-click-to-connect stay as they are.
extension _DLPeerCardHook on _PeerCardState {
  Widget _dlCard(BuildContext context, Peer peer) {
    final PeerTabModel peerTabModel = Provider.of(context);
    final tag = peer.tags.isNotEmpty ? peer.tags.first.toString() : null;
    return DLPeerCard(
      peer: peer,
      onConnect: () => widget.connect(context, peer.id),
      onFile: isWeb
          ? null
          : () => connect(context, peer.id, isFileTransfer: true),
      onMore: (pos) => _dlShowMenu(context, pos),
      tag: widget.tab == PeerTabIndex.ab ? tag : null,
      tagColor: widget.tab == PeerTabIndex.ab && tag != null
          ? gFFI.abModel.getCurrentAbTagColor(tag)
          : null,
      selected: peerTabModel.multiSelectionMode
          ? peerTabModel.isPeerSelected(peer.id)
          : null,
    );
  }

  /// DeskLink menu for the card's "⋮": the same entries as upstream (connect, file
  /// transfer, rename, favourites, remove…), drawn with our own widgets. Upstream's
  /// popup showed only the dots of Persian letters.
  Future<void> _dlShowMenu(BuildContext context, Offset pos) async {
    BasePeerCard? card;
    context.visitAncestorElements((e) {
      if (e.widget is BasePeerCard) {
        card = e.widget as BasePeerCard;
        return false;
      }
      return true;
    });
    if (card == null) {
      _menuPos = RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy);
      _showPeerMenu(widget.peer.id);
      return;
    }
    final items = await card!._buildMenuItems(context);
    if (!context.mounted) return;
    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'menu',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 90),
      pageBuilder: (ctx, _, __) => _DLMenu(items: items, at: pos),
    );
  }
}

class _DLMenu extends StatefulWidget {
  final List<MenuEntryBase<String>> items;
  final Offset at;
  const _DLMenu({required this.items, required this.at});
  @override
  State<_DLMenu> createState() => _DLMenuState();
}

class _DLMenuState extends State<_DLMenu> {
  final List<List<MenuEntryBase<String>>> _stack = [];
  final List<String> _titles = [];
  final Map<MenuEntryBase<String>, bool> _switch = {};

  List<MenuEntryBase<String>> get _cur =>
      _stack.isEmpty ? widget.items : _stack.last;

  @override
  void initState() {
    super.initState();
    _loadSwitches(widget.items);
  }

  Future<void> _loadSwitches(List<MenuEntryBase<String>> list) async {
    for (final e in list) {
      if (e is MenuEntrySwitch<String>) {
        final v = await e.getter();
        if (mounted) setState(() => _switch[e] = v);
      } else if (e is MenuEntrySwitch2<String>) {
        if (mounted) setState(() => _switch[e] = e.getter().value);
      }
    }
  }

  Widget _row(BuildContext context, {required Widget label, Widget? trailing,
      VoidCallback? onTap, bool danger = false}) {
    final enabled = onTap != null;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        alignment: AlignmentDirectional.centerStart,
        child: Row(children: [
          Expanded(
            child: DefaultTextStyle.merge(
              style: TextStyle(
                  fontSize: 13.5,
                  color: danger
                      ? const Color(0xFFEB5050)
                      : (enabled ? DLC.text(context) : DLC.mute(context))),
              child: label,
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 10), trailing],
        ]),
      ),
    );
  }

  List<Widget> _rows(BuildContext context) {
    final out = <Widget>[];
    final style = TextStyle(fontSize: 13.5, color: DLC.text(context));
    if (_stack.isNotEmpty) {
      out.add(_row(context,
          label: Text(_titles.last, style: style.copyWith(fontWeight: FontWeight.w700)),
          trailing: Icon(Icons.arrow_forward_rounded, size: 16, color: DLC.mute(context)),
          onTap: () => setState(() {
                _stack.removeLast();
                _titles.removeLast();
              })));
      out.add(Divider(height: 9, color: DLC.stroke(context)));
    }
    for (final e in _cur) {
      final enabled = e.enabled?.value ?? true;
      if (e is MenuEntryDivider<String>) {
        if (out.isNotEmpty && out.last is! Divider) {
          out.add(Divider(height: 9, color: DLC.stroke(context)));
        }
      } else if (e is MenuEntryButton<String>) {
        final label = e.childBuilder(enabled ? style : style.copyWith(color: DLC.mute(context)));
        final danger = label is Text &&
            (label.data ?? '') == translate('Delete');
        out.add(_row(context,
            label: label,
            danger: danger,
            onTap: enabled
                ? () {
                    Navigator.of(context).pop();
                    e.proc();
                  }
                : null));
      } else if (e is MenuEntrySwitchBase<String>) {
        final v = _switch[e] ?? false;
        out.add(_row(context,
            label: Text(e.text, style: style),
            trailing: Icon(v ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                size: 19, color: v ? DLC.accent : DLC.mute(context)),
            onTap: enabled
                ? () async {
                    final nv = !v;
                    setState(() => _switch[e] = nv);
                    if (e is MenuEntrySwitch<String>) {
                      await e.setter(nv);
                    } else if (e is MenuEntrySwitch2<String>) {
                      await e.setter(nv);
                    }
                    if (e.dismissOnClicked && mounted) Navigator.of(context).pop();
                  }
                : null));
      } else if (e is MenuEntrySubMenu<String>) {
        out.add(_row(context,
            label: Text(e.text, style: style),
            trailing: Icon(Icons.chevron_left_rounded, size: 18, color: DLC.mute(context)),
            onTap: enabled
                ? () {
                    setState(() {
                      _stack.add(e.entries);
                      _titles.add(e.text);
                    });
                    _loadSwitches(e.entries);
                  }
                : null));
      }
    }
    while (out.isNotEmpty && out.last is Divider) {
      out.removeLast();
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    const w = 264.0;
    final size = MediaQuery.of(context).size;
    final left = (widget.at.dx - w).clamp(8.0, size.width - w - 8);
    final top = widget.at.dy.clamp(8.0, size.height - 120);
    return Stack(children: [
      Positioned(
        left: left,
        top: top,
        width: w,
        child: Directionality(
          textDirection: dlDir,
          child: Material(
            color: DLC.dark(context) ? const Color(0xFF1B2224) : Colors.white,
            elevation: 12,
            shadowColor: Colors.black54,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: DLC.stroke(context))),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: size.height - top - 16),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _rows(context)),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
