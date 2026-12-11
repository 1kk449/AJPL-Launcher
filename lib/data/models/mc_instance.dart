import 'package:flutter/material.dart';
@immutable
class McInstance {
 final String id; // 唯一 id (内部)
 final String name; // 实例名 (例: "1.20.1 原版生存")
 final String version; // MC 版本 (例: "1.20.1")
 final int modCount;
 final int resourcePackCount;
 final InstanceStatus status;
 final String? modLoader; // fabric / forge / quilt, 可为 null

 const McInstance({
 required this.id,
 required this.name,
 required this.version,
 required this.modCount,
 required this.resourcePackCount,
 required this.status,
 this.modLoader,
 });

 factory McInstance.fromJson(Map<String, dynamic> json) => McInstance(
 id: json['id'] as String,
 name: json['name'] as String,
 version: json['version'] as String,
 modCount: (json['modCount'] as num?)?.toInt() ?? 0,
 resourcePackCount: (json['resourcePackCount'] as num?)?.toInt() ?? 0,
 status: InstanceStatus.fromString(json['status'] as String? ?? 'installed'),
 modLoader: json['modLoader'] as String?,
 );

 Map<String, dynamic> toJson() => {
 'id': id,
 'name': name,
 'version': version,
 'modCount': modCount,
 'resourcePackCount': resourcePackCount,
 'status': status.id,
 'modLoader': modLoader,
 };

 McInstance copyWith({
 String? id,
 String? name,
 String? version,
 int? modCount,
 int? resourcePackCount,
 InstanceStatus? status,
 String? modLoader,
 }) =>
 McInstance(
 id: id ?? this.id,
 name: name ?? this.name,
 version: version ?? this.version,
 modCount: modCount ?? this.modCount,
 resourcePackCount: resourcePackCount ?? this.resourcePackCount,
 status: status ?? this.status,
 modLoader: modLoader ?? this.modLoader,
 );
}

enum InstanceStatus {
 installed('已安装', Color(0xFF66D9A6)),
 readyToLaunch('可启动', Color(0xFF7FB3FF)),
 needsDownload('需下载', Color(0xFFFFB668)),
 corrupted('损坏', Color(0xFFFF6B8A));

 final String label;
 final Color color;
 const InstanceStatus(this.label, this.color);

 static InstanceStatus fromString(String id) {
 switch (id) {
 case 'installed':
 return InstanceStatus.installed;
 case 'ready':
 return InstanceStatus.readyToLaunch;
 case 'download':
 return InstanceStatus.needsDownload;
 case 'corrupted':
 return InstanceStatus.corrupted;
 default:
 return InstanceStatus.installed;
 }
 }

 String get id => switch (this) {
 InstanceStatus.installed => 'installed',
 InstanceStatus.readyToLaunch => 'ready',
 InstanceStatus.needsDownload => 'download',
 InstanceStatus.corrupted => 'corrupted',
 };
}
