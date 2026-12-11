import 'package:ajpl_launcher/data/services/mc_version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('剥离加载器后缀', () {
    expect(normalizeMcVersion('1.20.1-Fabric'), '1.20.1');
    expect(normalizeMcVersion('1.20.1-fabric'), '1.20.1');
    expect(normalizeMcVersion('1.21.4-neoforge-21.4.0'), '1.21.4');
    expect(normalizeMcVersion('1.20.1-forge-47.1.3'), '1.20.1');
    expect(normalizeMcVersion('1.20.1_Forge'), '1.20.1');
  });

  test('已经是纯版本号时不动', () {
    expect(normalizeMcVersion('1.20.1'), '1.20.1');
    expect(normalizeMcVersion(' 1.19 '), '1.19');
    expect(normalizeMcVersion('1.8.9'), '1.8.9');
  });

  test('快照与预发布版本保持可比较形式', () {
    expect(normalizeMcVersion('24w14a'), '24w14a');
    expect(normalizeMcVersion('1.20.1-rc1'), '1.20.1');
    expect(normalizeMcVersion('1.20.1-RC1'), '1.20.1');
  });
}
