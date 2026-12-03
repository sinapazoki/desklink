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
    final title = client.authorized
        ? client.disconnected
            ? dlT('${client.name} قطع شد', '${client.name} disconnected')
            : dlT('${client.name} وصل است', '${client.name} is connected')
        : dlT('${client.name} می‌خواهد وصل شود', '${client.name} wants to connect');
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: SizedBox(width: 54, height: 54, child: _dlAvatar()),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: DLC.text(context))),
              const SizedBox(height: 2),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: DLC.mute(context))),
            ],
          ),
        ),
        if (client.authorized && !client.disconnected)
          Obx(() => Text(formatDurationToTime(Duration(seconds: _time.value)),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: DLC.acc(context)))),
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
    return Tooltip(
      message: '$tooltipText: ${enabled ? 'ON' : 'OFF'}',
      waitDuration: Duration.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: canModify
            ? () => checkClickTime(widget.client.id, () => onTap?.call(!enabled))
            : null,
        child: Container(
          decoration: BoxDecoration(
            color: enabled ? DLC.soft(ctx) : DLC.tile(ctx),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: enabled ? const Color(0x5514A89B) : DLC.stroke(ctx)),
          ),
          padding: const EdgeInsets.all(4),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon,
                size: 20,
                color: enabled
                    ? (canModify ? DLC.acc(ctx) : DLC.acc(ctx).withOpacity(0.6))
                    : DLC.mute(ctx)),
            const SizedBox(height: 3),
            Text(tooltipText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 9.5,
                    color: enabled ? DLC.text(ctx) : DLC.mute(ctx))),
          ]),
        ),
      ),
    );
  }
}
