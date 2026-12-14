part of 'avatar.dart';

const _morphNames = [
  'jawOpen',
  'mouthRound',
  'mouthWide',
  'eyeBlink',
  'browRaise',
  'smile',
];

class _AvatarMesh {
  const _AvatarMesh(this.vertices, this.faces);

  final List<_AvatarVertex> vertices;
  final List<(int, int, int)> faces;

  static Future<_AvatarMesh> load() async {
    final bytes = await rootBundle.load('assets/models/mentor.glb');
    const order = Endian.little;
    if (bytes.getUint32(0, order) != 0x46546C67 ||
        bytes.getUint32(4, order) != 2 ||
        bytes.getUint32(8, order) != bytes.lengthInBytes ||
        bytes.getUint32(16, order) != 0x4E4F534A) {
      throw const FormatException('Encabezado GLB inválido.');
    }
    final jsonSize = bytes.getUint32(12, order);
    final bufferStart = 20 + jsonSize + 8;
    if (bytes.getUint32(bufferStart - 4, order) != 0x004E4942) {
      throw const FormatException('GLB sin bloque binario.');
    }
    final scene =
        jsonDecode(
              utf8.decode(
                bytes.buffer.asUint8List(bytes.offsetInBytes + 20, jsonSize),
              ),
            )
            as Map<String, dynamic>;
    final mesh = (scene['meshes'] as List).single as Map<String, dynamic>;
    final names = ((mesh['extras'] as Map)['targetNames'] as List)
        .cast<String>();
    if (!listEquals(names, _morphNames) ||
        (((scene['skins'] as List).single as Map)['joints'] as List).length !=
            2) {
      throw const FormatException(
        'El perfil del avatar necesita dos articulaciones y seis morphs.',
      );
    }

    (int, int) accessor(int index, int component, String type, int stride) {
      final a = (scene['accessors'] as List)[index] as Map;
      final view =
          (scene['bufferViews'] as List)[a['bufferView'] as int] as Map;
      final start =
          bufferStart +
          ((view['byteOffset'] as int?) ?? 0) +
          ((a['byteOffset'] as int?) ?? 0);
      final count = a['count'] as int;
      if (a['componentType'] != component ||
          a['type'] != type ||
          view['buffer'] != 0 ||
          view.containsKey('byteStride') ||
          start < bufferStart ||
          start + count * stride > bytes.lengthInBytes) {
        throw const FormatException(
          'Accessor incompatible con el perfil del avatar.',
        );
      }
      return (start, count);
    }

    List<_Point> vectors(int index) {
      final (at, count) = accessor(index, 5126, 'VEC3', 12);
      return List.generate(count, (i) {
        final start = at + i * 12;
        return _Point(
          bytes.getFloat32(start, order),
          -bytes.getFloat32(start + 4, order),
          bytes.getFloat32(start + 8, order),
        );
      }, growable: false);
    }

    final vertices = <_AvatarVertex>[];
    final faces = <(int, int, int)>[];
    for (final primitive in (mesh['primitives'] as List).cast<Map>()) {
      final attributes = primitive['attributes'] as Map;
      final positions = vectors(attributes['POSITION'] as int);
      final (joints, jointCount) = accessor(
        attributes['JOINTS_0'] as int,
        5121,
        'VEC4',
        4,
      );
      final (weights, weightCount) = accessor(
        attributes['WEIGHTS_0'] as int,
        5126,
        'VEC4',
        16,
      );
      if (jointCount != positions.length || weightCount != positions.length) {
        throw const FormatException('Rig con tamaños incompatibles.');
      }
      final deltas = [
        for (final target in primitive['targets'] as List)
          vectors((target as Map)['POSITION'] as int),
      ];
      final material =
          (scene['materials'] as List)[primitive['material'] as int] as Map;
      final rgb =
          ((material['pbrMetallicRoughness'] as Map)['baseColorFactor'] as List)
              .cast<num>();
      final color = Color.fromARGB(
        255,
        (rgb[0] * 255).round(),
        (rgb[1] * 255).round(),
        (rgb[2] * 255).round(),
      );
      final emissive = material.containsKey('emissiveFactor');
      final (indexStart, indexCount) = accessor(
        primitive['indices'] as int,
        5123,
        'SCALAR',
        2,
      );
      if (primitive['mode'] != 4 ||
          indexCount % 3 != 0 ||
          deltas.length != _morphNames.length ||
          deltas.any((delta) => delta.length != positions.length)) {
        throw const FormatException('Primitiva del avatar incompatible.');
      }
      final base = vertices.length;
      final normals = List.filled(positions.length, _Point.zero);
      for (var i = 0; i < indexCount; i += 3) {
        final at = indexStart + i * 2;
        final a = bytes.getUint16(at, order);
        final b = bytes.getUint16(at + 4, order);
        final c = bytes.getUint16(at + 2, order);
        final normal = (positions[b] - positions[a]).cross(
          positions[c] - positions[a],
        );
        normals[a] += normal;
        normals[b] += normal;
        normals[c] += normal;
        faces.add((base + a, base + b, base + c));
      }
      for (var i = 0; i < positions.length; i++) {
        final joint = bytes.getUint8(joints + i * 4);
        if (joint > 1 || bytes.getFloat32(weights + i * 16, order) != 1) {
          throw const FormatException(
            'El perfil requiere una influencia rígida por vértice.',
          );
        }
        vertices.add(
          _AvatarVertex(
            positions[i],
            normals[i].unit,
            color,
            emissive,
            joint == 1,
            [for (final delta in deltas) delta[i]],
          ),
        );
      }
    }
    if (faces.isEmpty) throw const FormatException('Avatar sin geometría.');
    return _AvatarMesh(vertices, faces);
  }
}

class _AvatarVertex {
  const _AvatarVertex(
    this.position,
    this.normal,
    this.color,
    this.emissive,
    this.head,
    this.morphs,
  );
  final _Point position, normal;
  final Color color;
  final bool emissive, head;
  final List<_Point> morphs;
}
