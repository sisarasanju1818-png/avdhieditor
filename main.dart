import 'dart:io';
import 'package:flutter/material.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'core.dart';

lib/void main() => runApp(MaterialApp(
    title: 'AVDHI EDITOR',
    theme: ThemeData.dark(useMaterial3: true),
    home: const Editor()));

class Editor extends StatefulWidget {
  const Editor({super.key});
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final p = Project();
  int sel = 0, res = 1080, fps = 30;
  VideoPlayerController? video;
  late Directory dir;
  bool ready = false, busy = false;
  double? progress;
  int? session;
  File get saved => File('${dir.path}/project.json');
  Clip? get clip => sel < p.clips.length ? p.clips[sel] : null;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    dir = await getApplicationDocumentsDirectory();
    try {
      if (await saved.exists()) p.restore(await saved.readAsString());
      // iOS can move the app folder between installs, so rebuild paths.
      p.clips = [for (final c in p.clips)
        Clip('${dir.path}/${c.path.split('/').last}', c.start, c.end,
            speed: c.speed, hasAudio: c.hasAudio)];
    } catch (_) {
      if (await saved.exists()) await saved.copy('${saved.path}.bad');
      say('Saved project could not be read; a backup was kept.');
    }
    setState(() => ready = true);
    await show(0);
  }

  void say(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> show(int i) async {
    final old = video;
    video = null;
    sel = p.clips.isEmpty ? 0 : i.clamp(0, p.clips.length - 1);
    setState(() {});
    await old?.dispose();
    final c = clip;
    if (c == null) return;
    final v = VideoPlayerController.file(File(c.path));
    try {
      await v.initialize();
      await v.seekTo(Duration(milliseconds: (c.start * 1000).round()));
      await v.setPlaybackSpeed(c.speed);
    } catch (_) {
      await v.dispose();
      return say('Cannot preview this clip.');
    }
    v.addListener(() {
      if (v.value.isPlaying && v.value.position.inMilliseconds >= c.end * 1000) v.pause();
    });
    if (!mounted || clip != c) return v.dispose();
    setState(() => video = v);
  }

  Future<void> changed([int? i]) async {
    final tmp = File('${saved.path}.tmp');
    await tmp.writeAsString(p.encode(), flush: true);
    await tmp.rename(saved.path);
    await show(i ?? sel);
  }

  Future<void> import() async {
    try {
      final x = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (x == null) return;
      setState(() => busy = true);
      final path = '${dir.path}/${DateTime.now().microsecondsSinceEpoch}.${x.name.split('.').last}';
      await File(x.path).copy(path);
      final info = (await FFprobeKit.getMediaInformation(path)).getMediaInformation();
      final length = double.tryParse(info?.getDuration() ?? '');
      if (length == null) return say('Unsupported video.');
      final audio = info!.getStreams().any((s) => s.getType() == 'audio');
      p.edit(() => p.clips.add(Clip(path, 0, length, hasAudio: audio)));
      await changed(p.clips.length - 1);
    } catch (e) {
      say('Import failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export() async {
    final out = '${(await getTemporaryDirectory()).path}/avdhi_${DateTime.now().millisecondsSinceEpoch}.mp4';
    final total = p.clips.fold(0.0, (s, c) => s + c.length);
    video?.pause();
    setState(() => progress = 0);
    final s = await FFmpegKit.executeWithArgumentsAsync(exportArgs(p, res, fps, out), (s) async {
      final code = await s.getReturnCode();
      var message = 'Export failed. Try 720p or free some storage.';
      try {
        if (ReturnCode.isCancel(code)) {
          message = 'Export cancelled.';
        } else if (ReturnCode.isSuccess(code)) {
          await Gal.putVideo(out);
          message = 'Saved to gallery.';
        }
      } catch (e) {
        message = 'Could not save to gallery: $e';
      }
      if (await File(out).exists()) await File(out).delete();
      if (mounted) setState(() => progress = null);
      say(message);
    }, null, (st) {
      if (mounted && progress != null) {
        setState(() => progress = (st.getTime() / 1000 / total).clamp(0, 1));
      }
    });
    session = s.getSessionId();
  }

  Widget tool(IconData icon, String label, VoidCallback? f) => TextButton(
      onPressed: f, child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon), Text(label)]));

  Widget pick<T>(T value, List<T> items, String Function(T) name, void Function(T) set) =>
      DropdownButton<T>(value: value, onChanged: (v) => set(v as T),
          items: [for (final i in items) DropdownMenuItem(value: i, child: Text(name(i)))]);

  @override
  Widget build(BuildContext context) {
    if (!ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final c = clip, v = video;
    final ui = Column(children: [
      Expanded(child: Center(child: v == null
          ? const Text('Import a video to start')
          : GestureDetector(
              onTap: () => v.value.isPlaying ? v.pause() : v.play(),
              child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))))),
      if (v != null) VideoProgressIndicator(v, allowScrubbing: true, padding: const EdgeInsets.all(12)),
      if (c != null && v != null) RangeSlider(
          key: ValueKey('${c.path}${c.start}${c.end}'),
          max: v.value.duration.inMilliseconds / 1000 > c.end ? v.value.duration.inMilliseconds / 1000 : c.end,
          values: RangeValues(c.start, c.end),
          onChanged: (_) {},
          onChangeEnd: (r) {
            if (r.end - r.start < 0.1) return;
            p.edit(() => p.clips[sel] = c.copy(start: r.start, end: r.end));
            changed();
          }),
      SizedBox(height: 64, child: ReorderableListView(
          scrollDirection: Axis.horizontal,
          onReorder: (a, b) {
            p.edit(() => p.clips.insert(b > a ? b - 1 : b, p.clips.removeAt(a)));
            changed(b > a ? b - 1 : b);
          },
          children: [for (var i = 0; i < p.clips.length; i++)
            GestureDetector(key: ValueKey('$i'), onTap: () => show(i), child: Container(
                width: 90, margin: const EdgeInsets.all(4), alignment: Alignment.center,
                color: i == sel ? Colors.deepPurple : Colors.white12,
                child: Text('${i + 1}  ${p.clips[i].length.toStringAsFixed(1)}s')))])),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        tool(Icons.add, 'Import', import),
        tool(Icons.content_cut, 'Split', v == null ? null : () {
          if (p.split(sel, v.value.position.inMilliseconds / 1000)) changed();
        }),
        tool(Icons.delete, 'Delete', c == null ? null : () {
          p.edit(() => p.clips.removeAt(sel));
          changed();
        }),
        tool(Icons.undo, 'Undo', p.canUndo ? () { p.undo(); changed(); } : null),
        tool(Icons.redo, 'Redo', p.canRedo ? () { p.redo(); changed(); } : null),
        if (c != null) pick<double>(c.speed, [0.5, 1, 1.5, 2], (s) => '${s}x', (s) {
          p.edit(() => p.clips[sel] = c.copy(speed: s));
          changed();
        }),
      ])),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        pick(p.ratio, ['9:16', '16:9', '1:1', '4:5'], (r) => r, (r) { p.edit(() => p.ratio = r); changed(); }),
        pick(res, [720, 1080, 2160], (r) => r == 2160 ? '4K' : '${r}p', (r) => setState(() => res = r)),
        pick(fps, [24, 30, 60], (f) => '$f fps', (f) => setState(() => fps = f)),
        FilledButton(onPressed: p.clips.isEmpty ? null : export, child: const Text('Export')),
      ]),
    ]);
    return Scaffold(
        appBar: AppBar(title: const Text('AVDHI EDITOR')),
        body: SafeArea(child: Stack(children: [
          ui,
          if (busy || progress != null) Positioned.fill(child: ColoredBox(color: Colors.black87,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                CircularProgressIndicator(value: progress),
                if (progress != null) TextButton(
                    onPressed: () => FFmpegKit.cancel(session), child: const Text('Cancel export')),
              ]))),
        ])));
  }
}
