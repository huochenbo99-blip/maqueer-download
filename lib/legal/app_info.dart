/// 上架资料：提交应用商店前，把下面三个“待填写”替换为真实信息。
class AppInfo {
  static const appName = '麻雀儿';
  static const version = '1.6.3';
  static const buildNumber = 14;

  /// 更新检查：优先 Gitee（国内直连），其次 GitHub，最后静态清单。
  static const giteeOwner = 'hcb0007';
  static const giteeRepo = 'maqueer-download';
  static const giteeApiUrl =
      'https://gitee.com/api/v5/repos/$giteeOwner/$giteeRepo/releases/latest';
  static const giteePageUrl = 'https://gitee.com/$giteeOwner/$giteeRepo/releases';

  static const githubOwner = 'huochenbo99-blip';
  static const githubRepo = 'maqueer-download';
  static const updateApiUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
  static const updatePageUrl =
      'https://github.com/$githubOwner/$githubRepo/releases/latest';

  /// GitHub API 不可达时的兜底清单（GitHub Pages 静态文件）
  static const updateManifestUrl =
      'https://$githubOwner.github.io/$githubRepo/version.json';

  /// 隐私政策版本：内容有实质变化时更新，App 会重新弹窗征求同意。
  static const privacyVersion = '2026-12-01';

  static const developer = String.fromEnvironment(
    'APP_DEVELOPER',
    defaultValue: '个人开发者',
  );
  static const contact = String.fromEnvironment(
    'APP_CONTACT',
    defaultValue: 'huochenbo99@gmail.com',
  );
  static const contactWechat = String.fromEnvironment(
    'APP_WECHAT',
    defaultValue: '18832319906',
  );
  static const appRecordNo = String.fromEnvironment(
    'APP_RECORD',
    defaultValue: '未备案（自用版）',
  );

  static const unofficial =
      '本应用为个人开发的非官方校园工具，与学校、教务系统及校园卡平台无隶属关系。';
}
