import 'dart:convert';

class Clip {
  final String path;
  final double start, end, speed; // seconds in source
  final bool hasAudio;
  const Clip(this.path, this.start, this.end, {this.speed = 1, this.hasAudio = true});
  double get length => (end - start) / speed;
  Clip copy({double? start, double? end, double? speed}) => Clip(path, start ?? this.start,
      end ?? this.end, speed: speed ?? this.speed, hasAudio: hasAudio);
  Map<String, dynamic> toJson() =>
      {'path': path, 'start': start, 'end': end, 'speed': speed, 'audio': hasAudio};
  static Clip fromJson(Map<String, dynamic> j) => Clip(j['path'],
      (j['start'] as num).toDouble(), (j['end'] as num).toDouble(),
      speed: (j['speed'] as num).toDouble(), hasAudio: j['audio']);
}

class Project {
  List<Clip> clips = [];
  String ratio = '9:16';
  final _undo = <String>[], _redo = <String>[];
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  String encode() => jsonEncode({'ratio': ratio, 'clips': clips.map((c) => c.toJson()).toList()});
  void restore(String s) {
    final j = jsonDecode(s);
    final list = [for (final c in j['clips']) Clip.fromJson(c)];
    ratio = j['ratio'];
    clips = list;
  }

  void edit(void Function() change) {
    _undo.add(encode());
    _redo.clear();
    change();
  }

  void undo() {
    if (!canUndo) return;
    _redo.add(encode());
    restore(_undo.removeLast());
  }

  void redo() {
    if (!canRedo) return;
    _undo.add(encode());
    restore(_redo.removeLast());
  }

  /// Splits clip [i] at [at] seconds of source time.
  bool split(int i, double at) {
    final c = clips[i];
    if (at - c.start < 0.1 || c.end - at < 0.1) return false;
    edit(() => clips.replaceRange(i, i + 1, [c.copy(end: at), c.copy(start: at)]));
    return true;
  }
}

/// [shortSide] is 720, 1080 or 2160.
(int, int) outputSize(String ratio, int shortSide) {
  final p = ratio.split(':').map(int.parse).toList();
  final long = (shortSide * (p[0] > p[1] ? p[0] / p[1] : p[1] / p[0]) / 2).round() * 2;
  return p[0] > p[1] ? (long, shortSide) : (shortSide, long);
}

List<String> exportArgs(Project p, int shortSide, int fps, String out) {
  final (w, h) = outputSize(p.ratio, shortSide);
  final args = <String>['-y'], graph = <String>[];
  var pads = '';
  for (var i = 0; i < p.clips.length; i++) {
    final c = p.clips[i];
    args.addAll(['-ss', '${c.start}', '-t', '${c.end - c.start}', '-i', c.path]);
    graph.add('[$i:v]setpts=(PTS-STARTPTS)/${c.speed},'
        'scale=$w:$h:force_original_aspect_ratio=decrease,'
        'pad=$w:$h:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=$fps,format=yuv420p[v$i]');
    graph.add(c.hasAudio
        ? '[$i:a]asetpts=PTS-STARTPTS,atempo=${c.speed},aresample=48000,'
            'aformat=channel_layouts=stereo[a$i]'
        : 'anullsrc=r=48000:cl=stereo,atrim=duration=${c.length}[a$i]');
    pads += '[v$i][a$i]';
  }
  graph.add('${pads}concat=n=${p.clips.length}:v=1:a=1[v][a]');
  return [...args, '-filter_complex', graph.join(';'), '-map', '[v]', '-map', '[a]',
    '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-c:a', 'aac', out];
}
