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
      onMore: (pos) {
        _menuPos = RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy);
        _showPeerMenu(peer.id);
      },
      tag: widget.tab == PeerTabIndex.ab ? tag : null,
      tagColor: widget.tab == PeerTabIndex.ab && tag != null
          ? gFFI.abModel.getCurrentAbTagColor(tag)
          : null,
      selected: peerTabModel.multiSelectionMode
          ? peerTabModel.isPeerSelected(peer.id)
          : null,
    );
  }
}
