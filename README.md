# GlassChat —— iMessage 风格本地 AI 聊天（iOS）

一个复刻 iOS iMessage 视觉的本地 AI 聊天 App，SwiftUI 编写，配 GitHub Actions 云端打包。
所有聊天记录、记忆、日记、配置全部 AES-GCM 加密存在手机本地，不上传任何服务器。

---

## 一、功能对照

| 需求 | 状态 |
|---|---|
| 自定义背景全局生效（纯色/本地图片），玻璃组件实时跟随模糊 | 已实现 |
| 液态玻璃：模糊半径 / 透明度 / 高光强度 / 边缘羽化 四参数实时调节 | 已实现（设置-外观） |
| 消息气泡毛玻璃独立开关 | 已实现 |
| 会话列表页：编辑 / 信息 / 设置、头像、未读蓝点、陌生号码标签、搜索、新建会话、滑动删除 | 已实现 |
| 聊天详情页：返回+未读角标、头像昵称右箭头、视频图标、带尾巴气泡、已读时间、加号+主题行+主输入区+语音按钮 | 已实现 |
| 双模式长期记忆（外置独立记忆模型 / 主模型工具调用），二选一切换 | 已实现 |
| 记忆库管理：按时间查看、手动编辑、删除、导出、召回条数与时间范围配置 | 已实现 |
| 自动日记：每日生成、最近 5 篇拼进系统提示词、日记库按日期查看/编辑/单篇导出、风格提示词自定义 | 已实现 |
| 分段发送：仅按空行拆分、发送间隔可配 | 已实现 |
| AI 主动发消息：间隔可配，AI 自主判断值不值得发 | 已实现 |
| 多套系统提示词模板保存与一键切换 | 已实现 |
| 回车行为切换（发送/换行）、已读回执开关、正在输入模拟开关 | 已实现 |
| 聊天记录导入（兼容 DeepSeek 官方导出 JSON）/ 导出单会话 / 导出全量 | 已实现 |
| 本地数据备份与恢复（一个 JSON 打包全部） | 已实现 |
| API 配置：接口地址、密钥、模型名、Token 上限；记忆模型可共用或独立配置 | 已实现 |

## 二、怎么打包出 IPA（全程不用 Mac）

1. 注册 GitHub（github.com），新建一个仓库（建议 Public，构建免费；Private 每月只有 200 分钟 Mac 构建额度）。
2. 把本文件夹里所有内容上传进仓库（网页上 Add file → Upload files，直接拖文件夹内容即可，保持目录结构）。
3. 打开仓库的 **Actions** 页面 → 左侧选 **Build iOS App** → **Run workflow**（或等 push 自动触发）。
4. 构建跑完（约 3-8 分钟），在该次运行页面底部 **Artifacts** 里下载 `GlassChat-ipa`，解压得到 `GlassChat.ipa`。

## 三、怎么装到 iPhone

免费 Apple ID 侧载（7 天有效期，到期重签一次即可；AltStore / SideStore 可在手机上自动续签）：

1. iPhone：设置 → 隐私与安全性 → 开发者模式 → 打开并重启。
2. Windows 电脑装 **Sideloadly**（sideloadly.io）或 **AltStore**（altstore.io）。
3. 数据线连手机，拖入 `GlassChat.ipa`，填你的 Apple ID，点 Start 安装。
4. 首次打开：设置 → 通用 → VPN与设备管理 → 信任你的开发者证书。

> 有付费开发者账号（$99/年）的话，可以在仓库 Secrets 里配 `P12_BASE64`、`P12_PASSWORD`、`PROFILE_BASE64`、`PROFILE_SPECIFIER`、`TEAM_ID`，就能出带签名的包，1 年有效（workflow 里已预留判断逻辑，配好即生效）。

## 四、使用说明

1. 打开 App → 右上角齿轮 → **进阶设置**：
   - 填主模型 API：DeepSeek 就填 `https://api.deepseek.com/v1`、密钥、`deepseek-chat`；
   - 本地模型（Ollama / llama.cpp 等）填 `http://你电脑的局域网IP:端口/v1`，密钥可以留空（已放开 HTTP 本地连接）。
2. 记忆模式二选一：
   - **外置独立记忆模型**：记忆提取走独立轻量模型（可共用主模型配置），主模型回复前自动召回相关记忆拼进上下文；
   - **主模型工具调用记忆**：主模型自己通过 save/search/update/delete_memory 四个函数读写记忆。
3. 人设：设置 → 基础 → 系统提示词模板，可保存多套、点选切换。
4. 外观：设置 → 外观，背景图从相册选，玻璃四参数调完立即生效。

## 五、已知限制（说实话）

- **本机（Windows）没有 Xcode，代码未经真机编译验证**，编译发生在 GitHub Actions 的 Mac 上。如果 Actions 报红，把报错日志发回来，我来修。
- **iOS 后台限制**：App 被系统杀掉后不会自己半夜跑（没有服务端）。日记和主动消息的定时器在 App 打开/回到前台时运行，会自动补生成错过的日记。
- **语音输入**用的是系统听写（SFSpeechRecognizer），音频由 Apple 的听写服务处理；不想用可以在系统设置里关掉听写权限。
- **玻璃模糊实现方式**：背景是 App 自己渲染的（纯色/图片），所以玻璃面板复刻背景做真模糊，模糊半径是真的可控；如果玻璃面板下面是滚动的消息内容，那部分内容不会被卷进模糊里。
- 免费证书签名 7 天过期，到期后用 Sideloadly 重装一次即可，聊天记录不会丢（数据在 App 沙盒里，覆盖安装保留）。

## 六、目录结构

```
GlassChat/
├── project.yml                  XcodeGen 工程描述（GitHub Actions 用它生成 .xcodeproj）
├── .github/workflows/build.yml  云端构建流水线：编译 → 打包 IPA → 上传产物
└── GlassChat/                   全部 Swift 源码
    ├── GlassChatApp.swift        入口 + 根视图（全局背景、深浅色、前台激活调度）
    ├── Models.swift              会话/消息/记忆/日记/设置 数据模型
    ├── StorageService.swift      AES-GCM 本地加密存储，密钥存 Keychain
    ├── APIService.swift          OpenAI 兼容接口（DeepSeek/本地模型/中转通用）
    ├── MemoryService.swift       双模式记忆、召回、日记生成、主动消息判断
    ├── ChatStore.swift           全局状态：发送流程、分段发送、定时任务、导入导出
    ├── GlassViews.swift          液态玻璃面板、全局背景、气泡形状、打字指示器
    ├── MessageBubbleView.swift   消息气泡（毛玻璃开关、已读时间）
    ├── ChatInputBar.swift        输入栏（加号菜单/主题行/语音/发送）
    ├── SpeechInputService.swift  语音转文字
    ├── ConversationListView.swift会话列表
    ├── ChatDetailView.swift      聊天详情
    ├── SettingsView.swift        设置（基础）+ 提示词模板编辑
    ├── SettingsAdvancedView.swift设置（进阶：记忆/日记/API/导入导出/备份）
    ├── SettingsAppearanceView.swift设置（外观：背景/玻璃参数/气泡/深浅色）
    └── DataManageViews.swift     记忆库 + 日记库
```
