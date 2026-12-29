# 知忆（ZhiYi）· lt

> 知人情冷暖，忆大爱无疆。

本地优先的「第二大脑 + 自动化中枢」：把通知、分享、截图、语音、PDF、网页、RSS、Webhook 收成统一事件，用规则/记忆/画布/BYOK 模型整理；数据默认留在本机。

## 目录

- `app/`：Flutter 工程（Dart 源码 `lib/`、原生 `platform/`、测试 `test/`）
- `docs/`：设计契约与实现文档
  - `设计稿-v2.md`（v9 冻结契约）、`审查报告.md`
  - `最终验收清单.md`、`真机测试矩阵.md`
  - `实现状态与偏差说明.md`（最终实现 vs 设计的口径）
  - `AI工作台与画布.md`（AI 工作台与工作流画布能力/边界）
  - `插件沙箱评估.md`、`SAF仓库直存评估.md`、`错误集锦.md`
- `market/`：插件市场静态索引（`index.json`）与官方模板 zip
- `.github/workflows/build.yml`：CI（默认只编译校验，不打包）

## 当前状态（2026-12-29）

功能清单 11 项已代码落地：

1. UI 深度还原 + 屏幕自适应（真玻璃模糊/拉丝金属/神经线动画/AI 轨道粒子/体积光/胶片颗粒/移动端左导航/字体缩放/安全区；首页 AI 工作台与规则画布已升级）
2. 平台入口后台化（通知监听原生直写主库、打开补跑规则、RSS 定时、NFC/Widget 自检；WorkManager 每小时真后台任务）
3. 规则引擎进阶（calendar/script 声明式沙箱/Shizuku/autoFill + 模板安装、新建规则）
4. 插件与模板生态（市场真实 zip、升级/回滚、声明式沙箱评估）
5. SAF 评估 + 加密仓库快照导出/导入
6. 备份与同步（WorkManager 真后台定时、WebDAV 加密、冲突合并、恢复演练）
7. BYOK（模型 embedding 可开关、Anthropic/Gemini 原生流式、自定义适配器/价格、费用页）
8. 其他页面（待办分类、定时简报/周报、时间机器操作级多步撤销+快照回滚、闪卡、导入向导、关于/更新）

> AI 工作台：多轮/流式/停止、模型切换、历史持久化、本地记忆引用、存记忆/生成待办、本地工具命令 `/待办 /记忆 /search /help`；对话与「AI 任务流」画布双轨同步，画布「AI 下一步」可把生成的提示词填回输入框由用户发送；规则画布：工具栏缩放/自动布局/小地图/分支标签。详见 `docs/AI工作台与画布.md`。
9. 工程与测试（单元/widget 测试、CI 静态分析/测试、可选发布签名、真机矩阵）
10. 验收与清理（过期文案、空按钮审计、最终验收清单）
11. 最终 UI 升级（两批：卡片玻璃化、动态神经线、节点/边发光、点阵画布、背景胶片颗粒；页面淡入+轻移、分支切换淡入、模糊在极简/移除动画时关闭）

> 品牌标语：**知人情冷暖，忆大爱无疆**（关于页与首次引导展示）。打包产物文件名为 **知忆-v0.1.<run>.apk**，Artifact 名为 **知忆-<run>**。

## 构建/测试

```bash
cd app
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
```

GitHub Actions 手动触发：
- `package=false`（默认）：只编译校验（analyze + config-only + Kotlin 编译），**不打包 APK**
- `package=true`：构建 release APK（Flutter 3.50 用 `--no-shrink` 避开缺类 R8；CI 会把插件 compileSdk 对齐到 36）；如果仓库 Secrets 配了 `KEYSTORE_B64/KEYSTORE_PASSWORD/KEY_ALIAS/KEY_PASSWORD`，会用 `apksigner` 重新签名；未配置则保留默认构建并在日志里说明

## 已知边界

详见 `docs/实现状态与偏差说明.md`：后台由 WorkManager（约每小时）+ 进程存活 Timer 共同驱动，厂商省电策略可能延后；通知/分享在 App 未打开时仍以原生直写/队列为主，规则处理在打开后补跑；SAF 不直接跑 SQLite；Shizuku 依赖外置 App（`shizuku_api` 为 GPL-3.0）；NFC/Widget 需真机操作；JS/WASM 沙箱暂不引入；费用为估算。真机验收请按 `docs/真机测试矩阵.md` 回填。

> 源码同时保存在手机内部存储：`/storage/emulated/0/知忆/`（设计稿、错误集锦、`lt/` 源码快照）。
