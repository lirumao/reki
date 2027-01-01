# Reki

离线中文月历。1.3.2 使用纯白界面，即使系统开启深色模式也保持白底。日期按本地年月日记录，区间包含首尾两天。无需账号，首次启动仅显示节假日。

[下载 Nightly](https://github.com/lirumao/reki/releases/tag/nightly) · [所有版本](https://github.com/lirumao/reki/releases) · [构建记录](https://github.com/lirumao/reki/actions/workflows/ci.yml)

发布成功后，下载 [arm64 APK](https://github.com/lirumao/reki/releases/download/nightly/reki-arm64-v8a.apk) 安装。对照 SHA256SUMS 检查文件，在 Android 文件管理器中打开并按系统提示授权安装。先看发布说明确认签名渠道。

<img src="test/month.png" width="320" alt="四月月历的 Flutter 测试渲染">

截图由 Flutter Widget 测试渲染，含测试日程，使用 Noto Sans SC 字体子集。设备上采用系统字体。

## 操作

- 左右滑动先翻完当月各页，再翻月。日程较多时按自然周分组，单周过长可续页。越过中线时月份标题与轻震同步更新，回弹取消则标题恢复且不重复震动。点年月后横滑年份或轻点相邻年份，再点月份跳转，双击回到本月。
- 长按约 400 毫秒后松开新建，滑到另一日期再松开可双向跨周选取。
- 点色带编辑或查看节日。点日期 查看所有事项，圆圈切换完成，左滑移除后可撤销。编辑已有日程时也可在浮层底部确认删除。
- 点年月导入或导出 JSON。导入按 ID 合并，重复 ID 以备份为准。文件为明文，请妥善保管。
- Drift 在应用支持目录保存 reki.sqlite。版本 2 迁移新增独立节假日缓存表。卸载、清除数据或更换签名之前请先导出。

## 开发

使用 Flutter stable 3.44.4、JDK 17、Android SDK 36。在 macOS 使用 Xcode 和 CocoaPods 运行 iOS 工程，真机需要自己的开发团队和签名。

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
flutter test integration_test/app_test.dart -d DEVICE_ID
flutter run
flutter build apk --release
```

Linux 上通过 flutter test --update-goldens 更新基准图，提交前人工检查差异。

## 构建与签名

main、PR、手动触发及 v 开头的标签共用一个工作流。依次执行依赖锁定、格式、分析、测试和 arm64-v8a APK 构建。成功后可在 Actions 下载 reki 产物。只有 push 的发布任务获得 contents 写权限。main 更新 nightly 预发行版，同一引用的新任务取消旧任务。版本标签必须为 vX.Y.Z 且与 pubspec.yaml 一致，生成发布说明。Android 构建号取同一工作流的 run_number 乘以 10000，预留分架构编号空间，勿删除重建工作流或回放旧版本覆盖新版。

在仓库外生成并安全备份密钥与密码。使用 JKS 可以分别设置两个密码。

```sh
keytool -genkeypair -keystore "$HOME/reki.jks" -storetype JKS -alias reki -keyalg RSA -keysize 3072 -validity 10000
base64 < "$HOME/reki.jks" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 -R lirumao/reki
```

在 GitHub 仓库 Settings → Secrets and variables → Actions → New repository secret 中分别添加 ANDROID_KEYSTORE_PASSWORD（库密码）、ANDROID_KEY_ALIAS（reki）和 ANDROID_KEY_PASSWORD（别名密码）。不要提交密码或密钥。本地正式构建设置 REKI_KEYSTORE 为绝对路径，并设置后三项环境变量。

正式标签缺少签名会失败。配置后请长期沿用同一密钥，Nightly 和正式版共享应用 ID 和数据。本地缺少密钥时禁止 release 构建。未配置时，非标签 CI 只生成带 .test.preview12 包名后缀和 -test 版本标识的调试签名测试包。临时签名在不同运行器间不稳定，可能需要备份、卸载再安装。长期使用前应配置持久签名。

## 中国大陆节假日

数据整理日期 2027-01-02。放假与调休依据国务院办公厅 [2024](https://www.gov.cn/zhengce/zhengceku/202310/content_6911528.htm)、[2025](https://www.gov.cn/zhengce/zhengceku/202411/content_6986383.htm)、[2026](https://www.gov.cn/zhengce/zhengceku/202511/content_7047091.htm)、[2027](https://www.gov.cn/zhengce/zhengceku/202611/content_7085102.htm) 年通知，参考 [holiday-cn](https://github.com/NateScarlet/holiday-cn) 的日期整理。上述四年之外仅列节日本日。

2000 至 2100 年节日本日由 tool/gen_festivals.py 按规则预生成，包含法定节日（元旦、除夕、春节、清明节、劳动节、端午节、中秋节、国庆节）以及元宵节、七夕节、重阳节、腊八节、情人节、妇女节、植树节、愚人节、青年节、母亲节、儿童节、父亲节、建党节、建军节、教师节、感恩节、万圣节、平安夜、圣诞节。不收录南北日期不同的小年，也不扩展其他 24 节气。脚本使用 tool/requirements.txt 固定的 lunar_python 1.5.2 计算农历与清明，只重写 festivals 和 dataDate，保留手工维护的 breaks、work 和 sources。

维护 assets/holidays/cn.json 中的 dataDate（数据日期）、festivals（本日）、breaks（放假起止及名称）、work（上班日期及关联节日）和 sources（通知网址）。应用启动时比较缓存与安装包内的 dataDate，取较新者，旧缓存或损坏缓存回退到安装包数据。发布到 main 后，在年月浮层点“更新节假日”从 GitHub 下载并缓存，远端版本较旧时不会覆盖本地数据。离线使用上次缓存或安装包内数据。更新不上传个人日程。
