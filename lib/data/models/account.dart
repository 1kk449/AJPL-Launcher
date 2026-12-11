import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
enum AccountType {
 offline,
 microsoft,
 authlibInjector;

 String get label {
 switch (this) {
 case AccountType.offline:
 return '离线账号';
 case AccountType.microsoft:
 return '微软登录';
 case AccountType.authlibInjector:
 return '外置登录';
 }
 }
}
@immutable
class AuthInfo {
 final String username;
 final String uuid; // 形如 "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
 final String accessToken; // type3 随机 UUID
 final String userType; // 与 FCL 一致, 离线账号也用 "msa"
 final String userProperties; // "{}"

 const AuthInfo({
 required this.username,
 required this.uuid,
 required this.accessToken,
 this.userType = 'msa',
 this.userProperties = '{}',
 });

 Map<String, dynamic> toJson() => {
 'username': username,
 'uuid': uuid,
 'accessToken': accessToken,
 'userType': userType,
 'userProperties': userProperties,
 };

 @override
 String toString() => 'AuthInfo($username, $uuid)';
}
@immutable
abstract class Account {
 final AccountType type;
 final bool isPortable;

 const Account({required this.type, this.isPortable = true});

 String get username;
 String get character;
 String get uuid;
 String get identifier;
 AuthInfo playOffline();
 AuthInfo logIn();

 Map<String, dynamic> toStorage();

 @override
 bool operator ==(Object other) {
 if (identical(this, other)) return true;
 return other is Account &&
 other.runtimeType == runtimeType &&
 other.username == username &&
 other.isPortable == isPortable;
 }

 @override
 int get hashCode => Object.hash(username, isPortable);
}
@immutable
class OfflineAccount extends Account {
 @override
 final String username;
 @override
 final String uuid;

 const OfflineAccount({
 required this.username,
 required this.uuid,
 bool isPortable = true,
 }) : super(type: AccountType.offline, isPortable: isPortable);

 @override
 String get character => username;
 @override
 String get identifier => '$username:$username';
 @override
 AuthInfo playOffline() => AuthInfo(
 username: username,
 uuid: uuid,
 accessToken: _generateRandomUuid(),
 userType: 'msa',
 userProperties: '{}',
 );
 @override
 AuthInfo logIn() => playOffline();

 @override
 Map<String, dynamic> toStorage() => {
 'type': 'offline',
 'username': username,
 'uuid': uuid,
 'portable': isPortable,
 'skin': null,
 };

 factory OfflineAccount.fromStorage(Map<String, dynamic> storage) {
 final username = storage['username'] as String;
 final uuid = (storage['uuid'] as String?) ?? '';
 final portable = storage['portable'] as bool? ?? true;
 return OfflineAccount(
 username: username,
 uuid: uuid.isEmpty ? UuidUtil.offlineUuid(username) : uuid,
 isPortable: portable,
 );
 }
}
@immutable
class MicrosoftAccount extends Account {
 @override
 final String username;
 @override
 final String uuid;
 final String? refreshToken;

 const MicrosoftAccount({
 required this.username,
 required this.uuid,
 this.refreshToken,
 bool isPortable = true,
 }) : super(type: AccountType.microsoft, isPortable: isPortable);

 @override
 String get character => username;

 @override
 String get identifier => 'microsoft:$username';
 @override
 AuthInfo playOffline() => AuthInfo(
 username: username,
 uuid: uuid,
 accessToken: _generateRandomUuid(),
 userType: 'msa',
 );

 @override
 AuthInfo logIn() {
 throw UnimplementedError('微软登录尚未接入, 当前版本仅保留 UI 占位');
 }

 @override
 Map<String, dynamic> toStorage() => {
 'type': 'microsoft',
 'username': username,
 'uuid': uuid,
 'refreshToken': refreshToken,
 'portable': isPortable,
 };

 factory MicrosoftAccount.fromStorage(Map<String, dynamic> storage) {
 return MicrosoftAccount(
 username: storage['username'] as String,
 uuid: (storage['uuid'] as String?) ?? '',
 refreshToken: storage['refreshToken'] as String?,
 isPortable: storage['portable'] as bool? ?? false,
 );
 }
}
class UuidUtil {
 UuidUtil._();
 static String offlineUuid(String username) {
 final bytes = Uint8List.fromList(
 utf8.encode('OfflinePlayer:$username'),
 );
 return _nameUUIDFromBytes(bytes);
 }
 static String _nameUUIDFromBytes(Uint8List input) {
 final digest = _md5(input);
 digest[6] = (digest[6] & 0x0f) | 0x30; // version 3
 digest[8] = (digest[8] & 0x3f) | 0x80; // variant IETF

 final hex = digest.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
 return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
 '${hex.substring(16, 20)}-${hex.substring(20, 32)}';
 }
 static String randomUuid() {
 final bytes = Uint8List(16);
 final now = DateTime.now().microsecondsSinceEpoch;
 final rnd = _xorshift32(now);
 for (var i = 0; i < 16; i++) {
 bytes[i] = (rnd() & 0xff);
 }
 bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
 bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant IETF
 final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
 return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
 '${hex.substring(16, 20)}-${hex.substring(20, 32)}';
 }
}

String _generateRandomUuid() => UuidUtil.randomUuid();
Uint8List _md5(Uint8List input) {
 final md5 = _MD5();
 return md5.compute(input);
}

class _MD5 {
 static const List<int> _s = [
 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
 ];

 static const List<int> _k = [
 0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
 0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
 0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
 0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
 0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
 0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
 0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
 0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
 ];

 int _lrot(int x, int c) => (x << c) | (x >> (32 - c));

 Uint8List compute(Uint8List message) {
 final msg = List<int>.from(message);

 final origLenBits = message.length * 8;
 msg.add(0x80);
 while (msg.length % 64 != 56) {
 msg.add(0);
 }
 for (var i = 0; i < 8; i++) {
 msg.add((origLenBits >> (8 * i)) & 0xff);
 }

 int a0 = 0x67452301;
 int b0 = 0xefcdab89;
 int c0 = 0x98badcfe;
 int d0 = 0x10325476;

 for (var chunkStart = 0; chunkStart < msg.length; chunkStart += 64) {
 final m = List<int>.filled(16, 0);
 for (var j = 0; j < 16; j++) {
 m[j] = msg[chunkStart + j * 4] |
 (msg[chunkStart + j * 4 + 1] << 8) |
 (msg[chunkStart + j * 4 + 2] << 16) |
 (msg[chunkStart + j * 4 + 3] << 24);
 }

 int a = a0, b = b0, c = c0, d = d0;

 for (var i = 0; i < 64; i++) {
 int f;
 int g;
 if (i < 16) {
 f = (b & c) | (~b & d);
 g = i;
 } else if (i < 32) {
 f = (d & b) | (~d & c);
 g = (5 * i + 1) % 16;
 } else if (i < 48) {
 f = b ^ c ^ d;
 g = (3 * i + 5) % 16;
 } else {
 f = c ^ (b | ~d);
 g = (7 * i) % 16;
 }
 f = (f + a + _k[i] + m[g]) & 0xFFFFFFFF;
 a = d;
 d = c;
 c = b;
 b = (b + _lrot(f, _s[i])) & 0xFFFFFFFF;
 }

 a0 = (a0 + a) & 0xFFFFFFFF;
 b0 = (b0 + b) & 0xFFFFFFFF;
 c0 = (c0 + c) & 0xFFFFFFFF;
 d0 = (d0 + d) & 0xFFFFFFFF;
 }

 final out = Uint8List(16);
 for (var i = 0; i < 4; i++) {
 out[i] = (a0 >> (8 * i)) & 0xff;
 out[i + 4] = (b0 >> (8 * i)) & 0xff;
 out[i + 8] = (c0 >> (8 * i)) & 0xff;
 out[i + 12] = (d0 >> (8 * i)) & 0xff;
 }
 return out;
 }
}

int Function() _xorshift32(int seed) {
 var x = seed == 0 ? 1 : seed;
 return () {
 x ^= x << 13;
 x ^= x >>> 17; // ignore: avoid_shift_out_of_bounds (int 是 64 位, 右移安全)
 x ^= x << 5;
 return x;
 };
}
