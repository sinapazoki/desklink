part of 'server_page.dart';

// DESKLINK-BRAND: incoming-connection window in the DeskLink style (glass background,
// clean header with timer, labelled permission tiles, larger buttons). Upstream logic.

final bool _dlCm = true;

Widget _dlCmBg(BuildContext context, Widget child) {
  final dark = DLC.dark(context);
  return Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: dark
            ? const [Color(0xFF0F2F2C), Color(0xFF0A0F10), Color(0xFF0C1622)]
            : const [Color(0xFFD5F1EC), Color(0xFFE8F0EE), Color(0xFFE3ECF5)],
      ),
    ),
    child: Directionality(textDirection: dlDir, child: child),
  );
}

extension _DLCmHeader on _CmHeaderState {
  Widget _dlHeader(BuildContext context) {
    final type = client.type_();
    final sub = [
      client.peerId,
      if (type == ClientType.terminal) translate('Terminal'),
      if (type == ClientType.file) translate('Transfer file'),
      if (type == ClientType.camera) translate('View camera'),
      if (client.portForward.isNotEmpty) 'Port Forward: ${client.portForward}',
    ].join(' · ');
    final live = client.authorized && !client.disconnected;
    final chipText = !client.authorized
        ? dlT('درخواست اتصال', 'Request')
        : client.disconnected
            ? dlT('قطع شد', 'Disconnected')
            : null;
    final chipColor = !client.authorized
        ? const Color(0xFFF0C46B)
        : client.disconnected
            ? const Color(0xFF8B9A9B)
            : const Color(0xFF7EE2B6);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(width: 46, height: 46, child: _dlAvatar()),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(client.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: DLC.text(context))),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: DLC.mute(context))),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: chipColor.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: live
              ? Obx(() => Text(
                  '● ${formatDurationToTime(Duration(seconds: _time.value))}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: chipColor)))
              : Text(chipText!,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: chipColor)),
        ),
        if (client.authorized &&
            (type == ClientType.remote ||
                type == ClientType.file ||
                type == ClientType.camera))
          IconButton(
            tooltip: translate(type == ClientType.file ? 'Transfer file' : 'Chat'),
            onPressed: () => checkClickTime(client.id, () {
              if (type == ClientType.file) {
                gFFI.chatModel.toggleCMFilePage();
              } else {
                gFFI.chatModel
                    .toggleCMChatPage(MessageKey(client.peerId, client.id));
              }
            }),
            icon: Icon(
                type == ClientType.file
                    ? Icons.folder_outlined
                    : Icons.chat_bubble_outline_rounded,
                size: 20,
                color: DLC.acc(context)),
          ),
      ]),
    );
  }

  Widget _dlAvatar() {
    final img = buildAvatarWidget(
        avatar: client.avatar, size: 54, borderRadius: 17, fallback: null);
    if (img != null) return img;
    return Container(
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            colors: [Color(0xFF2C5D8F), Color(0xFF1F6F6A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
      ),
      child: Text(client.name.isNotEmpty ? client.name[0] : '?',
          style: const TextStyle(
              fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white)),
    );
  }
}

extension _DLCmPerms on _PrivilegeBoardState {
  Widget _dlPermTile(bool enabled, IconData icon, Function(bool)? onTap,
      String tooltipText, bool canModify) {
    final ctx = context;
    return InkWell(
      onTap: canModify
          ? () => checkClickTime(widget.client.id, () => onTap?.call(!enabled))
          : null,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: DLC.stroke(ctx))),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [
          Icon(icon,
              size: 17, color: enabled ? DLC.acc(ctx) : DLC.mute(ctx)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(tooltipText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: DLC.text(ctx))),
          ),
          DLToggle(
              value: enabled,
              onChanged: canModify
                  ? (v) => checkClickTime(
                      widget.client.id, () => onTap?.call(v))
                  : null),
        ]),
      ),
    );
  }
}
