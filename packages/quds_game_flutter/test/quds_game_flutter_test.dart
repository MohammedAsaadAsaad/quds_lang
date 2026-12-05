import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_game_flutter/quds_game_flutter.dart';

/// Builds a valid minimal binary glTF 2.0 (`.glb`) triangle buffer in memory.
Uint8List _buildSampleGlbTriangle() {
  final verts = Float32List.fromList([
    0.0,
    1.0,
    0.0,
    -1.0,
    -1.0,
    0.0,
    1.0,
    -1.0,
    0.0,
  ]);
  final idxs = Uint16List.fromList([0, 1, 2]);
  // Pad binary buffer to 4-byte alignment
  final rawBinLen = verts.buffer.lengthInBytes + idxs.buffer.lengthInBytes;
  final paddedBinLen = (rawBinLen + 3) & ~3;
  final binBytes = Uint8List(paddedBinLen);
  binBytes.setRange(0, verts.buffer.lengthInBytes, verts.buffer.asUint8List());
  binBytes.setRange(
    verts.buffer.lengthInBytes,
    rawBinLen,
    idxs.buffer.asUint8List(),
  );

  final jsonObj = {
    'asset': {'version': '2.0'},
    'buffers': [
      {'byteLength': paddedBinLen},
    ],
    'bufferViews': [
      {
        'buffer': 0,
        'byteOffset': 0,
        'byteLength': verts.buffer.lengthInBytes,
      },
      {
        'buffer': 0,
        'byteOffset': verts.buffer.lengthInBytes,
        'byteLength': idxs.buffer.lengthInBytes,
      },
    ],
    'accessors': [
      {
        'bufferView': 0,
        'componentType': 5126,
        'count': 3,
        'type': 'VEC3',
      },
      {
        'bufferView': 1,
        'componentType': 5123,
        'count': 3,
        'type': 'SCALAR',
      },
    ],
    'meshes': [
      {
        'primitives': [
          {
            'attributes': {'POSITION': 0},
            'indices': 1,
          },
        ],
      },
    ],
  };

  final rawJson = utf8.encode(jsonEncode(jsonObj));
  final paddedJsonLen = (rawJson.length + 3) & ~3;
  final jsonBytes = Uint8List(paddedJsonLen);
  jsonBytes.setRange(0, rawJson.length, rawJson);
  for (var i = rawJson.length; i < paddedJsonLen; i++) {
    jsonBytes[i] = 0x20; // space padding per glTF 2.0 spec
  }

  final totalLen = 12 + 8 + paddedJsonLen + 8 + paddedBinLen;
  final out = Uint8List(totalLen);
  final bd = ByteData.sublistView(out);
  bd.setUint32(0, 0x46546C67, Endian.little); // "glTF"
  bd.setUint32(4, 2, Endian.little); // version 2
  bd.setUint32(8, totalLen, Endian.little);

  // Chunk 0: JSON
  bd.setUint32(12, paddedJsonLen, Endian.little);
  bd.setUint32(16, 0x4E4F534A, Endian.little);
  out.setRange(20, 20 + paddedJsonLen, jsonBytes);

  // Chunk 1: BIN
  final binHeader = 20 + paddedJsonLen;
  bd.setUint32(binHeader, paddedBinLen, Endian.little);
  bd.setUint32(binHeader + 4, 0x004E4942, Endian.little);
  out.setRange(binHeader + 8, binHeader + 8 + paddedBinLen, binBytes);
  return out;
}

void main() {
  test('parseObjModel3D & parseGlbModel3D parse and normalize geometry cleanly',
      () {
    const obj = '''
# Simple pyramid with quad base (tests fan triangulation + normalization)
v 0 2 0
v -1 0 -1
v 1 0 -1
v 1 0 1
v -1 0 1
f 1 2 3
f 1 3 4
f 1 4 5
f 1 5 2
f 2 5 4 3
''';
    final objModel = parseObjModel3D(obj);
    expect(objModel.vertexCount, 5);
    expect(objModel.triangleCount, 6); // 4 sides + 2 triangles from quad base
    for (final coord in objModel.vertices) {
      expect(coord.abs(), lessThanOrEqualTo(0.5001));
    }

    final glbBytes = _buildSampleGlbTriangle();
    final glbModel = parseGlbModel3D(glbBytes);
    expect(glbModel.vertexCount, 3);
    expect(glbModel.triangleCount, 1);

    final glbFromUri = parseGlbBase64Model3D(
      'data:model/gltf-binary;base64,${base64Encode(glbBytes)}',
    );
    expect(glbFromUri.vertexCount, 3);
    expect(glbFromUri.triangleCount, 1);
  });

  test(
      'quds:engine3d scene.model (.obj & .glb), cameraOrbit & smooth followCamera work across frames',
      () async {
    final glbDataUri =
        'data:model/gltf-binary;base64,${base64Encode(_buildSampleGlbTriangle())}';
    final session = QudsSession();
    addTearDown(session.dispose);

    final code = '''
use quds:engine3d as e3d

clk = e3d.animate(fps: 60)
st = e3d.store(tx: 0.0)
st.tx = st.tx + 2.0

s = e3d.scene("Model Showcase", preset: "space")
s.followCamera(target: [st.tx, 0.0, 0.0], offset: [0.0, 4.0, -10.0], smooth: 6.0)
s.model("pyramid_obj", pos: [-2.0, 1.0, 4.0], scale: 2.0, color: "#F59E0B", obj: """
v 0 1 0
v -1 0 -1
v 1 0 -1
v 0 0 1
f 1 2 3
f 1 3 4
f 1 4 2
f 2 4 3
""")
s.model("tri_glb", pos: [2.0, 1.0, 4.0], scale: 2.0, color: "#38BDF8", glb: "$glbDataUri")
s.render()
''';

    final r1 = await session.run(code);
    expect(r1.succeeded, isTrue, reason: '${r1.error}');
    final sc1 = r1.outputs.whereType<QudsGame3DSceneOutput>().last;
    expect(sc1.meshes.length, 2);
    expect(sc1.meshes[0].kind, 'mesh');
    expect(sc1.meshes[0].indices?.length, 12);
    expect(sc1.meshes[1].kind, 'mesh');
    expect(sc1.meshes[1].indices?.length, 3);

    // Next frame: smooth followCamera moves progressively toward new target instead of snapping
    final r2 = await session.stepFrame(1.0 / 60.0);
    expect(r2.succeeded, isTrue);
    final sc2 = r2.outputs.whereType<QudsGame3DSceneOutput>().last;
    expect(sc2.camera.x, greaterThan(sc1.camera.x));
    expect(sc2.camera.x, lessThan(4.0));
  });

  testWidgets(
      'QudsGame3DCanvas paints custom .obj/.glb meshes, 3D sprites with afterburners, and streams touch coordinates',
      (tester) async {
    final glbModel = parseGlbModel3D(_buildSampleGlbTriangle());
    final scene = QudsGame3DSceneOutput(
      title: 'Canvas Test',
      animation: const QudsAnimationSpec(fps: 60, time: 1.25),
      camera: const QudsCamera3D(x: 0, y: 3, z: -8, tx: 0, ty: 1, tz: 8),
      meshes: [
        QudsMesh3D(
          id: 'custom_glb',
          kind: 'mesh',
          x: 0,
          y: 1,
          z: 5,
          sx: 2,
          sy: 2,
          sz: 2,
          color: '#38BDF8',
          vertices: glbModel.vertices,
          indices: glbModel.indices,
        ),
      ],
      sprites: const [
        QudsSprite3D(
          id: 'jet',
          texture:
              'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+X2dIAAAAASUVORK5CYII=',
          x: 0,
          y: 1.2,
          z: 0,
          width: 4.5,
          height: 2.2,
          roll: 0.12,
          glowColor: '#38BDF8',
          thrusterColor: '#F97316',
          thrusterPower: 1.5,
        ),
      ],
    );

    Map<String, Object?>? lastPtr;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QudsGame3DCanvas(
            scene: scene,
            height: 360,
            onPointerEvent: (p) => lastPtr = p,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('quds_game3d_canvas')), findsOneWidget);

    final center =
        tester.getCenter(find.byKey(const Key('quds_game3d_canvas')));
    await tester.dragFrom(center, const Offset(60, 0));
    await tester.pump();
    expect(lastPtr, isNotNull);
    expect(lastPtr!['active'], isTrue);
    expect(lastPtr!['down'], isFalse);
  });

  test(
      'QudsGameHostBridge exposes textures, SFX mute guard, haptics, and command queue',
      () async {
    final sfx = <String>[];
    final haptics = <String>[];
    final bridge = QudsGameHostBridge(
      textures: const {'road': 'data:image/png;base64,AA=='},
      onSfx: sfx.add,
      onHaptic: haptics.add,
    );
    bridge.enqueueCommand('boost');
    final session = QudsSession(hostModules: [bridge.toHostModule()]);
    addTearDown(session.dispose);

    final res = await session.run('''
use host:horizon as h
c1 = h.pollCommand()
c2 = h.pollCommand()
h.sfx("turbo")
h.haptic("medium")
t = h.tex("road")
print("{c1}|{c2}|{t}")
''');
    expect(res.succeeded, isTrue, reason: '${res.error}');
    expect(res.stdout.trim(), 'boost||data:image/png;base64,AA==');
    expect(sfx, ['turbo']);
    expect(haptics, ['medium']);

    // Muting suppresses further SFX calls
    bridge.muted = true;
    await session.run('use host:horizon as h\nh.sfx("boom")');
    expect(sfx, ['turbo']);
  });

  test(
      'QudsAudioSynthesizer produces valid 16-bit PCM RIFF/WAVE buffers for SFX presets and waveforms',
      () {
    for (final preset in const [
      'laser',
      'boom',
      'ring',
      'reward',
      'codepush',
      'turbo',
      'launch',
      'alarm',
      'click',
    ]) {
      final wav = QudsAudioSynthesizer.synthesizeSfx(preset, volume: 0.8);
      expect(wav.length, greaterThan(44), reason: 'preset $preset too short');
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
      // Verify at least one non-zero PCM sample
      expect(wav.sublist(44).any((b) => b != 0), isTrue);
    }

    for (final wave in const ['sine', 'square', 'saw', 'triangle']) {
      final wav = QudsAudioSynthesizer.synthesizeTone(
        freqHz: 440,
        durationMs: 80,
        wave: wave,
        volume: 0.6,
      );
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(wav.length, greaterThan(44 + 2000));
    }
  });

  test(
      'QudsPlatformAudioBackend dispatches quds:audio sfx, tone, hum, stop, and mute commands from Quds',
      () async {
    final session = QudsSession();
    addTearDown(session.dispose);

    final res = await session.run('''
use quds:audio as audio
audio.sfx("laser", volume: 0.9, pitch: 1.2)
audio.tone(523.25, ms: 90, wave: "triangle", volume: 0.5)
audio.hum("jet", freq: 145.0, volume: 0.3, wave: "saw")
''');
    expect(res.succeeded, isTrue, reason: '${res.error}');
    expect(res.audioOutputs, hasLength(3));

    final backend = QudsPlatformAudioBackend(enableNativePlayback: false);
    addTearDown(backend.dispose);

    backend.dispatchOutputs(res.audioOutputs);
    expect(backend.activeHums.containsKey('jet'), isTrue);
    expect(backend.activeHums['jet']!.freq, closeTo(145.0, 0.01));

    // Muting immediately silences active hum channels
    backend.muted = true;
    expect(backend.activeHums, isEmpty);

    // Unmuting then stopping via quds:audio stop/stopAll works cleanly
    backend.muted = false;
    final stopRes = await session.run('''
use quds:audio as audio
audio.hum("engine", freq: 110.0)
audio.stop("engine")
''');
    expect(stopRes.succeeded, isTrue, reason: '${stopRes.error}');
    backend.dispatchOutputs(stopRes.audioOutputs);
    expect(backend.activeHums, isEmpty);
  });

  testWidgets(
      'QudsCameraController, QudsCameraSelectorSheet, s.cameraRig, and host.model work across all 6 modes',
      (tester) async {
    final cam = QudsCameraController();
    addTearDown(cam.dispose);

    expect(cam.mode, QudsCameraMode.chase);
    expect(cam.cycleMode(), QudsCameraMode.cockpit);
    cam.setZoom(1.3);
    expect(cam.zoom, closeTo(1.3, 0.001));
    cam.adjustOrbit(dYaw: 0.25, dPitch: 0.15);
    expect(cam.orbitYaw, closeTo(0.25, 0.001));

    final baseCam = const QudsCamera3D(x: 0, y: 4, z: -9, tx: 0, ty: 1, tz: 20);
    final moved = cam.applyTo(baseCam, dt: 0.1);
    expect(moved.fov, greaterThan(baseCam.fov));

    // Render QudsCameraSelectorSheet and pick Top-Down mode
    QudsCameraMode? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QudsCameraSelectorSheet(
            controller: cam,
            isArabic: true,
            onModeSelected: (m) => picked = m,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('quds_camera_selector_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cam_mode_topdown')));
    await tester.pump();
    expect(cam.mode, QudsCameraMode.topDown);
    expect(picked, QudsCameraMode.topDown);

    // Verify s.cameraRig() + host.model() + host.camMode() inside Quds
    const triObj = 'v 0 1 0\nv -1 0 0\nv 1 0 0\nf 1 2 3\n';
    final bridge = QudsGameHostBridge(
      textures: const {'road': 'data:image/png;base64,AA=='},
      models: const {'ship': triObj},
      cameraController: cam,
    );
    final session = QudsSession(hostModules: [bridge.toHostModule()]);
    addTearDown(session.dispose);

    final run = await session.run('''
use quds:engine3d as e3d
use host:horizon as host
clk = e3d.animate(fps: 60)
s = e3d.scene("CamRigTest", preset: "space")
s.cameraRig(mode: host.camMode(), target: [0.0, 1.2, 2.5], boost: 1.0, bank: 0.3, distance: host.camZoom(), smooth: 0.0, fov: 65.0)
s.model("heroObj", pos: [0.0, 1.0, 6.0], scale: 3.0, obj: host.model("ship"))
s.render()
''');
    expect(run.succeeded, isTrue, reason: '${run.error}');
    final sc = run.outputs.whereType<QudsGame3DSceneOutput>().last;
    expect(sc.camera.y, greaterThan(10.0)); // Top-down high elevation
    expect(sc.camera.fov, greaterThan(72.0)); // Boost FOV surge applied
    final heroMesh = sc.meshes.firstWhere((m) => m.id == 'heroObj');
    expect(heroMesh.kind, 'mesh');
    expect(heroMesh.indices?.length, 3);
  });

  test(
      'parseObjModel3D supports vn/vt/usemtl/mtllib colors & automatic smooth vertex normals',
      () {
    const mtl = '''
newmtl GoldCap
Kd 0.96 0.62 0.04
newmtl TealBase
Kd 0.06 0.72 0.51
''';
    final colors = parseMtlColors(mtl);
    expect(colors['GoldCap'], '#F59E0A');
    expect(colors['TealBase'], '#0FB882');

    const obj = '''
mtllib gem.mtl
v 0 1 0
v -1 0 -1
v 1 0 -1
v 1 0 1
v -1 0 1
vn 0 1 0
vn -0.7 0.2 -0.7
vn 0.7 0.2 -0.7
vn 0.7 0.2 0.7
vn -0.7 0.2 0.7
vt 0.5 1.0
vt 0.0 0.0
vt 1.0 0.0
usemtl GoldCap
f 1/1/1 2/2/2 3/3/3
f 1/1/1 3/2/3 4/3/4
usemtl TealBase
f 1/1/1 4/2/4 5/3/5
f 1/1/1 5/2/5 2/3/2
''';
    expect(extractObjMtlFiles(obj), ['gem.mtl']);

    final parsed = parseObjModel3D(obj, mtlColors: colors);
    expect(parsed.vertexCount, greaterThanOrEqualTo(5));
    expect(parsed.triangleCount, 4);
    expect(parsed.normals, isNotNull);
    expect(parsed.normals!.length, parsed.vertexCount * 3);
    expect(parsed.uvs, isNotNull);
    expect(parsed.uvs!.length, parsed.vertexCount * 2);
    expect(parsed.faceColors, ['#F59E0A', '#F59E0A', '#0FB882', '#0FB882']);

    // Without explicit vn, area-weighted smooth vertex normals are auto-generated
    const plainObj = '''
v 0 1 0
v -1 0 0
v 1 0 0
v 0 0 1
f 1 2 3
f 1 3 4
f 1 4 2
''';
    final autoNorm = parseObjModel3D(plainObj);
    expect(autoNorm.normals, isNotNull);
    final normals = autoNorm.normals!;
    expect(normals.length, autoNorm.vertexCount * 3);
    // Every vertex normal must be non-zero unit length
    for (var i = 0; i < autoNorm.vertexCount; i++) {
      final nx = normals[i * 3];
      final ny = normals[i * 3 + 1];
      final nz = normals[i * 3 + 2];
      final len = nx * nx + ny * ny + nz * nz;
      expect(len, closeTo(1.0, 0.05));
    }
  });
}
