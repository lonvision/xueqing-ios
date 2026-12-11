# 学情助手（XueQing）

每天拍学生作业，AI 自动批改并归类错误，每周一键生成学情报告。
这是一个 iOS 17+ 的 SwiftUI App，**不需要 Mac**：用 GitHub Actions 编译，再自签安装到手机。

## 功能（MVP）

| 页面 | 功能 |
|---|---|
| 今日 | 当天连拍进度卡片，一键「继续连拍」从上次停下的学生接着拍；已拍 / 未批改 / 已批改统计，一键 AI 批改；今天录入的作业带缩略图和状态。**按名单连拍**为深色全屏：学生头像条可跳转任意学生，支持系统文档扫描（自动裁边、多页）和从相册导入（**自动识别照片拍摄日期**，旧照片按当天日期存档），默认只保存照片 |
| 学生 | 学生详情页可**从相册批量导入作业照片**：读取拍摄日期（EXIF，没有时用相册记录的时间），同一天的照片合成一份作业；**用本机文字识别自动判断科目**（可选手机自带识别或内置 PaddleOCR）（纸上写的科目名、英文字母占比、数字算式、语文/数学常见题型词），导入前可核对日期、科目和作业名；顶部切换班级、搜索姓名；本周平均、今日未交、需关注统计；每个学生显示本周正确率、最近 5 次趋势和今日状态（正确率连续下滑会标红）；批量粘贴名单导入，拖动排序 |
| 作业详情 | 顶部大分数和正确率；**AI 批改后在照片上用红圈标出错题和题号**，可切换圈注/原图；错题卡片（点卡片高亮照片上对应的圈，点编辑修改题号、类型、知识点、说明或去掉圈注）；底部操作栏：保存、分享、重批、确认无误 |
| 学情 | **自定义时间段**做学情总结：本周 / 上周 / 本月 / 近 30 天，或任选起止日期；全班平均正确率及与之前同长度时段的对比、正确率走势、高频错误和共性薄弱点；单个或一键为全班生成学情总结；导出 PDF 并分享 |
| 设置 | 管理多个 AI 服务（Claude、通义千问、豆包、DeepSeek、Kimi、智谱、OpenAI、Gemini、自定义）；批改和学情总结可分别选用；**本机文字识别引擎**（手机自带 / PaddleOCR）及识别测试页；年级、报告读者、自定义错误类型 |

## 目录结构

```
project.yml                  XcodeGen 工程描述（代替 .xcodeproj）
.github/workflows/build.yml  云端编译出未签名 IPA
XueQing/
  App/        入口、Tab 结构
  Models/     SwiftData 数据模型、设置项、按周计算日期
  Services/   Claude 接口、作业分析队列、学情总结生成与 PDF、照片存储、钥匙串
    OCR/      本机文字识别：系统 Vision 与内置 PaddleOCR（Core ML）
  Resources/OCR/  PaddleOCR PP-OCRv5 手机版模型（PPOCRDet / PPOCRRec.mlpackage）和字典
  Views/      各页面
scripts/convert_ppocr_coreml.py  把 PaddleOCR 的 ONNX 模型转成 Core ML（只在更新模型时用）
```

## 本机文字识别（手机自带 / PaddleOCR）

设置 →「本机文字识别」可以选两种引擎，都在手机上运行，不联网、不花 API 费用：

| 引擎 | 说明 |
|---|---|
| 手机自带 | iOS 系统的 Vision 文字识别，印刷体好，中文手写一般 |
| PaddleOCR（默认） | 内置百度开源的 PP-OCRv5 手机版（检测 4.7 MB + 识别 16 MB），已转成苹果的 Core ML 格式，可用神经网络引擎加速；中文手写识别更好 |

目前用于导入照片时自动识别科目；「文字识别测试」页可以选一张作业照片，分别用两种引擎识别，对比框出的文字、准确度和耗时。PaddleOCR 出错时会自动退回系统识别。

模型来自 [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR)（Apache-2.0）的 ONNX 版本（[RapidOCR](https://github.com/RapidAI/RapidOCR) 提供），用 `scripts/convert_ppocr_coreml.py` 转换。没有用 ONNX Runtime 的 iOS 包，因为微软官方的 Swift 包仓库和下载地址都已经不可用，转成 Core ML 后不依赖任何第三方二进制。

## 一、编译：GitHub Actions

1. 在 GitHub 新建仓库，建议设为 **Public**（macOS 编译时长免费；私有仓库的免费额度大约只够编译 20–40 次/月）。
2. 把本目录推送上去：
   ```bash
   cd xueqing-ios
   git init && git add . && git commit -m "init"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/xueqing-ios.git
   git push -u origin main
   ```
3. 推送代码**不会**自动编译。需要安装包时，打开仓库的 **Actions → Build unsigned IPA → Run workflow** 手动运行，或推送 `v` 开头的标签（如 `git tag v0.2.0 && git push origin v0.2.0`），等待编译完成（约 5–10 分钟）。
4. 在运行详情页底部的 **Artifacts** 下载 `XueQing-ipa`，解压得到 `XueQing.ipa`。

编译失败时，在同一页面下载 `build-log` 查看报错。

## 二、安装：自签

任选一种：

- **Sideloadly**（Windows / Mac 电脑）：手机连电脑，拖入 IPA，登录 Apple ID，点 Start。
- **SideStore**（之后可在手机上自己续签，推荐）：按官网教程装好后，在 SideStore 里导入 IPA。
- **AltStore**：电脑运行 AltServer，手机和电脑在同一 Wi-Fi 时自动续签。

首次打开前：在 **设置 → 通用 → VPN 与设备管理** 里信任你的开发者证书；iOS 16 起还要打开 **设置 → 隐私与安全性 → 开发者模式**。

### 免费 Apple ID 的限制
- **每 7 天要重签一次**，否则 App 打不开（数据不会丢）。
- 一个 Apple ID 最多同时装 3 个自签 App。
- 不能用 iCloud 同步、远程推送。本项目没有用到这些功能。
- **删除 App 会清空所有数据**。重签、覆盖安装时 Bundle ID 保持不变，数据就会保留。

## 三、首次使用

1. **设置 → 管理 AI 服务**：添加或编辑服务，填入模型名称和 API Key，点「测试连接与 JSON 输出」；回到设置页，分别选择批改和学情总结使用的服务；再填年级、选报告读者，按学科调整错误类型。
2. **学生**：新建班级 → 右上角菜单 → 批量导入名单（直接粘贴）。
3. **今日**：右上角选班级 → 点「开始连拍」/「继续连拍」。默认只保存照片（可在设置里打开「拍完照自动 AI 批改」）。
4. 需要批改时，在作业详情、今日列表、学生页或报告页点「AI 批改」（排队进行，同时最多 2 份），或者手动录入结果。核对后点「确认无误」。
5. **学情**：选时间段（或自定义起止日期）→ 为全班生成学情总结 → 点进某个学生 → 右上角分享 PDF。

## 关于 AI 调用

App 内可以添加多个 AI 服务（设置 → 管理 AI 服务），**作业批改**和**学情总结**可以分别选用不同的服务。

| 接口类型 | 适用 | 说明 |
|---|---|---|
| Claude（Anthropic 接口） | Claude 官方或兼容中转 | 原生 Messages API，结构化输出保证 JSON 格式 |
| OpenAI 兼容接口 | 通义千问、豆包、DeepSeek、Kimi、智谱、OpenAI、Gemini、自建中转等 | `POST {地址}/chat/completions`，`Authorization: Bearer <Key>` |

- **批改作业必须用支持图片（视觉）的模型**。DeepSeek 等纯文字模型适合拿来生成学情总结，更省钱。
- 预设只填好了接口地址。**模型名称请到各平台控制台复制**，因为模型更新很快，写死在 App 里容易过期。
- 批改结果需要 JSON。OpenAI 兼容接口可以选三种「JSON 输出方式」：JSON Schema（最严格）/ JSON 模式 / 仅靠提示词。测试报错就往后换。
- 每个服务的 Key 分别存在本机钥匙串里，不会进入代码或 GitHub。
- **不会把学生姓名发给 AI**。报告里称呼「孩子」或「该生」，姓名只在本机拼接。
- 照片长边压缩到 1600px 再上传，以控制费用。
- 错题圈注：AI 同时返回每道错题所在的页码和位置（0–1000 归一化坐标），App 在本地画圈。定位准确度取决于模型的视觉能力，个别圈不准时可以在错题里点「去掉圈注」。
- 作业照片会发送给你选用的 AI 平台，请留意各平台的数据政策。
- API 地址支持 **http** 和 https（例如局域网里自建的中转或本地模型 `http://192.168.1.10:8000/v1`）。http 不加密，Key 和照片会明文传输，只建议在局域网内使用。
- 只自己用时，Key 放在钥匙串里即可；**要给别人用，必须改成走自建后端**，不要把 Key 分发出去。

## 下一步（路线图）

- [ ] 数据备份/导出（打包成 zip 存到「文件」App）：**自签环境下优先做**
- [ ] 删除学生时同步清理照片文件
- [ ] 学情总结 PDF 自动分页（目前是单页长图）
- [ ] 全班 AI 讲评报告（共性错题）
- [ ] 正确率趋势图（Swift Charts）
- [ ] 错题本导出打印
- [ ] 付费开发者账号 → iCloud 同步、TestFlight 分发

## 本地开发（可选，有 Mac 时）

```bash
brew install xcodegen
xcodegen generate
open XueQing.xcodeproj
```
