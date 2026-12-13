part of '../../main.dart';

class ExportSheet extends StatefulWidget {
  const ExportSheet({super.key, required this.plan, this.volume});
  final Plan plan;
  final Volume? volume;
  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<ExportSheet> {
  bool get zip => widget.volume != null;
  bool get available =>
      widget.plan.count > 0 && widget.plan.steps.length <= 128;
  bool get tooLong =>
      widget.plan.steps.any((s) => (s.seed?.length ?? 0) > 2048);
  late bool attach = available && widget.volume?.bucket != 'read';
  // Embedding (machine data) and displaying (human guide) are independent choices.
  late bool embed = !tooLong;
  bool display = false;
  bool get includeSeed => attach && widget.plan.keyed && embed;
  late final name = TextEditingController(
    text: widget.volume?.zipName ?? ZipName.initial,
  );
  final nameFocus = FocusNode();
  bool firstTap = true;
  String? error;

  @override
  void dispose() {
    nameFocus.dispose();
    name.dispose();
    super.dispose();
  }

  void submit() {
    final invalid = zip ? ZipName.error(name.text) : null;
    if (invalid != null) {
      setState(() => error = invalid);
      nameFocus.requestFocus();
      return;
    }
    Navigator.pop(context, {
      if (zip) 'zipName': '${ZipName.stem(name.text)}.zip',
      'attach': attach,
      'keys': includeSeed,
      'showKeys': includeSeed && display,
    });
  }

  Widget nameField(BuildContext c) => TextField(
    key: const ValueKey('zipName'),
    controller: name,
    focusNode: nameFocus,
    enableSuggestions: false,
    autocorrect: false,
    maxLines: 1,
    textInputAction: TextInputAction.done,
    style: TextStyle(fontSize: 16, color: c.fg, fontWeight: FontWeight.w600),
    onTap: () {
      if (firstTap) {
        firstTap = false;
        name.selection = TextSelection(
          baseOffset: 0,
          extentOffset: name.text.length,
        );
      }
    },
    onChanged: (text) => setState(() {
      firstTap = false;
      if (error != null) error = ZipName.error(text);
    }),
    onSubmitted: (value) {
      setState(() {
        error = ZipName.error(value);
        if (error == null) name.text = ZipName.stem(value);
      });
    },
    decoration: InputDecoration(
      hintText: '输入名称',
      hintStyle: TextStyle(color: c.hint),
      prefixIcon: Icon(Icons.edit_outlined, size: 20, color: c.muted),
      suffixIcon: name.text.trimRight().toLowerCase().endsWith('.zip')
          ? null
          : Padding(
              padding: const EdgeInsets.only(right: 15),
              child: Center(
                widthFactor: 1,
                child: label('.zip', size: 15, weight: 7, color: c.muted),
              ),
            ),
      errorText: error,
      errorMaxLines: 2,
      filled: true,
      fillColor: c.soft,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: rr(15),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: rr(15),
        borderSide: BorderSide(color: c.accent, width: 1.3),
      ),
    ),
  );

  @override
  Widget build(BuildContext c) {
    final ext = widget.plan.output ? 'jpg' : 'png';
    final n = widget.volume?.count ?? 0;
    final reader = widget.volume?.bucket == 'read';
    final example = [
      if (attach) 'step.png',
      '1.$ext',
      if (n > 1) '2.$ext',
      if (n > 3) '…',
      if (n > 2) '$n.$ext',
    ].join('   ');
    Widget option(
      String title,
      IconData icon,
      bool value,
      ValueChanged<bool> update,
    ) => press(
      onTap: () => update(!value),
      child: Row(
        children: [
          Icon(icon, color: c.muted, size: 21),
          gap(11),
          Expanded(
            child: label(title, color: c.fg, size: 15, weight: 6, lines: 2),
          ),
          SizedBox(
            height: 49,
            child: CupertinoSwitch(
              value: value,
              onChanged: update,
              activeTrackColor: violet,
              inactiveTrackColor: c.night
                  ? const Color(0xff454960)
                  : const Color(0xffd6d9e7),
            ),
          ),
        ],
      ),
    );
    final summary = !widget.plan.keyed
        ? '步骤数据自动加密，导入时无需口令。'
        : !embed
        ? '只加密步骤和种子编号，不保存种子值。导入时需补填。'
        : display
        ? '步骤和种子会一起加密，但任何人都能在图面看到种子。'
        : '步骤和种子一起加密，图面不显示种子。持有本应用的人可直接还原。';
    return SlidePanel(
      zip ? '打包导出' : '导出步骤图',
      subtitle: zip ? '$n 张图片 · 按当前顺序编号' : '${widget.plan.count} 次变换 · PNG 图片',
      footer: Btn(
        zip ? '保存 ZIP' : '保存步骤图',
        submit,
        icon: Icons.file_download_outlined,
      ),
      children: [
        if (zip) ...[
          gap(5),
          label('压缩包名称', color: c.fg, size: 14.5, weight: 7),
          gap(9),
          nameField(c),
          gap(15),
        ],
        Panel(
          color: c.tint,
          radius: 15,
          shade: false,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    zip ? Icons.folder_zip_outlined : Icons.image_outlined,
                    color: c.accent,
                    size: 20,
                  ),
                  gap(7),
                  Expanded(
                    child: label(
                      zip ? '压缩包内容' : 'step.png',
                      size: 15,
                      weight: 7,
                      color: c.accent,
                    ),
                  ),
                ],
              ),
              gap(7),
              label(
                zip ? example : '包含原操作和还原顺序，不含原图或路径。请保留原始 PNG。',
                size: 13.5,
                color: c.fg,
                lines: null,
              ),
            ],
          ),
        ),
        gap(10),
        if (zip && available)
          option(
            '内置步骤图',
            Icons.layers_outlined,
            attach,
            (v) => setState(() {
              attach = v;
              if (!v) display = false;
            }),
          ),
        if (attach && widget.plan.keyed) ...[
          if (tooLong)
            noteLine(c, '有种子超过 2048 字符，不能嵌入。', warn: true)
          else
            option(
              '嵌入种子',
              Icons.key_rounded,
              embed,
              (v) => setState(() {
                embed = v;
                if (!v) display = false;
              }),
            ),
          if (embed)
            option(
              '在图面显示种子',
              display
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              display,
              (v) => setState(() => display = v),
            ),
        ],
        if (attach) noteLine(c, summary, warn: includeSeed && display),
        if (zip && attach && reader)
          noteLine(c, '再次读取会撤销本次还原。若要保留眼前的画面，请关闭内置步骤图。', warn: true),
        if (zip && !available && widget.plan.steps.length > 128)
          noteLine(c, '记录超过 128 步，本次只打包图片。', warn: true),
        if (zip && (widget.volume!.skipped > 0 || widget.volume!.scaled > 0))
          noteLine(
            c,
            '此次跳过 ${widget.volume!.skipped} 张，缩小 ${widget.volume!.scaled} 张。按成功处理的图片重新编号。',
            warn: true,
          ),
        if (widget.plan.lossy) noteLine(c, '包含 JPG，有损图不能保证完全还原。', warn: true),
      ],
    );
  }
}
