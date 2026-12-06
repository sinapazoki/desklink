part of 'address_book.dart';

// DESKLINK-BRAND: address book layout in the DeskLink style (side panel with books and
// colored tags, header with add button, DeskLink cards). Dialogs and data are upstream's.
extension _DLAddressBook on _AddressBookState {
  Widget _dlAbLandscape() {
    final ab = gFFI.abModel;
    Widget side(String label, IconData icon, bool on, VoidCallback onTap,
        {Color? dot, int? count}) {
      return InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          margin: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(
            color: on ? DLC.soft(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(children: [
            if (dot != null)
              Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                      color: dot, borderRadius: BorderRadius.circular(3)))
            else
              Icon(icon,
                  size: 16, color: on ? DLC.acc(context) : DLC.sub(context)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                      color: on ? DLC.acc(context) : DLC.sub(context))),
            ),
            if (count != null)
              Text(dlNum('$count'),
                  style: TextStyle(fontSize: 12, color: DLC.mute(context))),
          ]),
        ),
      );
    }

    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 2),
          child: Text(t,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: DLC.sub(context))),
        );

    return Obx(() {
      final names = ab.addressBookNames();
      final cur = ab.currentName.value;
      final peers = ab.currentAbPeers;
      final tags = ab.currentAbTags;
      final sel = ab.selectedTags;
      final canWrite = ab.current.canWrite();
      String bookLabel(String n) => ab.addressbooks[n]?.isPersonal() == true
          ? dlT('دفترچه‌ی من', 'My address book')
          : n;
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 210,
          child: Padding(
            padding: const EdgeInsets.only(top: 18),
            child: DLGlass(
              padding: const EdgeInsets.all(14),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    title(dlT('دفترچه‌ها', 'Address books')),
                    for (final n in names)
                      side(
                          bookLabel(n),
                          ab.addressbooks[n]?.isPersonal() == true
                              ? Icons.contacts_outlined
                              : Icons.share_outlined,
                          n == cur,
                          () => ab.setCurrentName(n)),
                    Divider(height: 20, color: DLC.stroke(context)),
                    title(dlT('برچسب‌ها', 'Tags')),
                    side(dlT('همه', 'All'), Icons.label_outline, sel.isEmpty,
                        () => sel.clear(),
                        dot: const Color(0xFF8B9A9B), count: peers.length),
                    for (final t in tags)
                      side(t, Icons.label_outline, sel.contains(t), () {
                        if (sel.contains(t)) {
                          sel.remove(t);
                        } else {
                          sel.add(t);
                        }
                      },
                          dot: ab.getCurrentAbTagColor(t),
                          count: peers.where((p) => p.tags.contains(t)).length),
                    if (canWrite)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: abAddTag,
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: Text(dlT('برچسب جدید', 'New tag'),
                              style: const TextStyle(fontSize: 13)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 22),
        Expanded(
          child: Column(children: [
            DLPageHeader(
              title: dlT('دفترچه‌ی آدرس', 'Address book'),
              subtitle: Text(dlNum(
                  '${sel.isEmpty ? bookLabel(cur) : sel.join('، ')} · ${dlT('${peers.length} دستگاه', '${peers.length} devices')}')),
              actions: [
                if (canWrite)
                  ElevatedButton.icon(
                    onPressed: addIdToCurrentAb,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(dlT('افزودن', 'Add')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: DLC.accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                const DLSearchBox(),
                const DLViewToggle(),
              ],
            ),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: AddressBookPeersView(menuPadding: widget.menuPadding),
              ),
            ),
          ]),
        ),
      ]);
    });
  }
}
