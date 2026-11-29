/// External `pub.dev` plugin wrapping `package:crypto` for SHA-256 and
/// HMAC-SHA256 clinical record signing (`use host:crypto as crypto`).
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/web.dart';

QudsWebPlugin createPlugin() => QudsWebPlugin(
      name: 'crypto',
      modules: [
        QudsHostModule.builder(
          'host:crypto',
          description:
              'Cryptographic SHA-256 & HMAC-SHA256 signing via package:crypto.',
        ).function('sha256', (pos, named, ctx) {
          final text = pos.isNotEmpty ? '${pos[0]}' : '';
          return sha256.convert(utf8.encode(text)).toString();
        }).function('hmacSha256', (pos, named, ctx) {
          final key = pos.isNotEmpty ? '${pos[0]}' : '';
          final msg = pos.length > 1 ? '${pos[1]}' : '';
          final hmac = Hmac(sha256, utf8.encode(key));
          return hmac.convert(utf8.encode(msg)).toString();
        }).build(),
      ],
    );
