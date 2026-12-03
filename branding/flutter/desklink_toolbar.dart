part of 'remote_toolbar.dart';

// DESKLINK-BRAND: floating glass session toolbar: peer name, delay / fps and session time
// at the start, a label under every top-level button (horizontal toolbar only).
// All menus and actions are upstream's.

bool _dlLabels = false;

Widget _dlLabeled(Widget button, String tooltip) {
  if (!_dlLabels) return button;
  return Column(mainAxisSize: MainAxisSize.min, children: [
    button,
    SizedBox(
      width: 54,
      child: Text(translate(tooltip),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 10, color: Color(0xFFAEBBBB))),
    ),
    const SizedBox(height: 4),
  ]);
}

Widget _dlGlassBar(BorderRadius radius, Widget child) {
  return Container(
    decoration: BoxDecoration(
      borderRadius: radius,
      boxShadow: const [
        BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 10))
      ],
    ),
    child: ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xA00E1618),
            borderRadius: radius,
            border: Border.all(color: const Color(0x1FFFFFFF)),
          ),
          child: child,
        ),
      ),
    ),
  );
}

class _DLSessionInfo extends StatefulWidget {
  final String id;
  final FFI ffi;
  const _DLSessionInfo({required this.id, required this.ffi});
  @override
  State<_DLSessionInfo> createState() => _DLSessionInfoState();
}

class _DLSessionInfoState extends State<_DLSessionInfo> {
  final _start = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alias = bind.mainGetPeerOptionSync(id: widget.id, key: 'alias');
    final host = widget.ffi.ffiModel.pi.hostname;
    final name = alias.isNotEmpty
        ? alias
        : host.isNotEmpty
            ? host
            : widget.id;
    final q = widget.ffi.qualityMonitorModel.data;
    final e = DateTime.now().difference(_start);
    String two(int v) => v.toString().padLeft(2, '0');
    final time = e.inHours > 0
        ? '${e.inHours}:${two(e.inMinutes % 60)}:${two(e.inSeconds % 60)}'
        : '${two(e.inMinutes)}:${two(e.inSeconds % 60)}';
    final parts = [
      if ((q.delay ?? '').isNotEmpty) '${q.delay}',
      if ((q.fps ?? '').isNotEmpty) '${q.fps} fps',
      time,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 9,
          height: 9,
          decoration: const BoxDecoration(
            color: Color(0xFF22C58B),
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x4022C58B), spreadRadius: 3)],
          ),
        ),
        const SizedBox(width: 9),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFEAF1F0))),
            ),
            Text(parts.join(' · '),
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 11, color: Color(0xFF8B9A9B))),
          ],
        ),
        const SizedBox(width: 8),
        Container(width: 1, height: 34, color: const Color(0x1FFFFFFF)),
      ]),
    );
  }
}
