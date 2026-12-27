import 'package:avdhi_editor/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('split, undo, redo, reload', () {
    final p = Project()..edit(() {});
    p.clips = [const Clip('a.mp4', 0, 10)];
    expect(p.split(0, 4), true);
    expect(p.clips.length, 2);
    p.undo();
    expect(p.clips.length, 1);
    p.redo();
    final q = Project()..restore(p.encode());
    expect(q.clips[1].start, 4);
  });
  test('output sizes', () {
    expect(outputSize('9:16', 1080), (1080, 1920));
    expect(outputSize('16:9', 720), (1280, 720));
    expect(outputSize('4:5', 1080), (1080, 1350));
  });
}
