# tools

设备连接 / 安装 / 引导脚本。**跨平台:Windows 原生(Git Bash)/ WSL2 / Linux 都能跑。**

路径都用 `$(dirname "${BASH_SOURCE[0]}")` 解析,可以从任意目录调用。
平台差异(adb 解析、超时命令、临时目录、python)统一在 `_common.sh` 里抹平,
详见它的头部注释。

## 跨平台速记

| | Windows 原生(Git Bash) | WSL2 / Linux |
|---|---|---|
| adb | `tools/platform-tools/adb.exe`(脚本自动解析) | 系统 PATH 里的 adb |
| USB 引导 Pico | 直接跑 `pico-usb.sh` | 同样跑 `pico-usb.sh`(它内部会调 Windows 侧 adb) |
| 构建应用 | 需自装 JDK 17 + Android SDK;脚本会自动探 `%LOCALAPPDATA%\Android\Sdk` 与 `C:\Program Files\Eclipse Adoptium\jdk-17*`,也可用 `ANDROID_HOME` / `JAVA_HOME` 显式指定 | `/opt/android-sdk`、`/opt/jdk/...`(见 docs/01) |
| 脚本临时文件 | `$TMP`(默认仓库 `.tmp/`,可用 `EASYANDROID_TMP` 覆盖) | `/tmp` |
| 侧载到电视 | `tv-install.sh` 直接可用(需 aapt2) | 同左 |

**别直接调 `timeout`** —— Git Bash 的 PATH 里 `C:\Windows\system32` 常排在前面,
`timeout` 命中的是 Windows 自带那个(语法是 `timeout /T 5`,不接受 GNU 写法)。
脚本里一律用 `_common.sh` 导出的 `run_timeout`。

**Windows 原生 python 的路径** —— Git Bash 的 `/e/foo` 对 Windows python 是
不存在的路径。把路径传给 python 前过 `pyfile`(在 `_common.sh` 里)。

**`win_of` 是「按需转换」,`winpath` 是「无条件转换」,`gitpath` 是「按需 + 混合形式」** ——
三者服务不同场景:

- **`win_of`**:只在 Windows 原生 shell 里转。它服务 `$ADB` / `$PY`,而那两个在
  WSL 上就是 Linux 版,**POSIX 路径才对** —— 在 WSL 上原样返回不是漏了 `wslpath`,
  而是这样才对。同类的还有 `new-app.sh` 写 `sdk.dir`。
- **`winpath`**:不做平台判断,**无条件**转成 Windows 路径。服务那些「无论如何
  都是 Windows 原生程序」的消费方,典型是 Windows 版 `gh.exe` 从 WSL 里调。
  踩过:把 `/mnt/e/.../x.apk` 直接传给 gh 上传,报 `no matches found for /mnt/e/...`。
- **`gitpath`**:和 `win_of` 一样按平台判断(git 在 WSL 上是 Linux 程序),但给的是
  **混合形式** `E:/EasyAndroid`(cygpath `-m`)而不是反斜杠。因为 `$REPO` 除了喂
  `git -C`,还大量用于 `"$REPO/version.properties"` 这类 **bash 侧**拼接 ——
  反斜杠会拼出 `E:\EasyAndroid/version.properties`,能用但很脆。

判断标准就两句话:**消费路径的那个程序,会不会随平台换实现?** 会 → `win_of` / `gitpath`;
不会 → `winpath`。**转出来的路径还要不要给 bash 用?** 要 → 用 `gitpath` 的混合形式,
避免反斜杠。

**`.bat` 工具还要多一步**:`apksigner`(build-tools)、`sdkmanager`(cmdline-tools)是
**批处理脚本**,开头硬校验 `%JAVA_HOME%\bin\java.exe` —— 而基座的 `$JAVA_HOME` 是 POSIX
形式,批处理认不出,直接报 `JAVA_HOME is set to an invalid directory: /c/Program Files/...`。
(`java.exe` / `keytool.exe` 是原生启动器,`JAVA_HOME` 无效时会回落注册表,所以它们**不报错**
—— 只有 `.bat` 会硬报。)调这类工具统一走 `bt_run`:

```bash
bt_run apksigner verify --print-certs "$(win_of "$apk")"
```

它只在**这一次子进程**里把 `JAVA_HOME` 转成 Windows 形式,不影响 bash 侧的 gradlew。

**从 `aapt2 dump badging` 取字段别写 `sed` 表达式**。常见写法
`sed -n "s/^package:.*versionName='\([^']*\)'.*/\1/p"` 在受管环境里会被 MSYS2 的参数
还原打断(表达式里那对 `'` 被当成引号),直接报 ``unterminated `s' command`` ——
**取值变空,再伪装成「版本号不一致」「包名取不到」这类业务结论**。统一走基座的:

```bash
badging_field "$(badging)" "package:" versionName      # → 0.5.0
badging_field "$(badging)" "package:" name             # 不会误取 launchable-activity 的 name
badging_field "$(badging)" "application-label:" ""     # 没有 `=` 的行,取 `:` 之后
```

**判断「大文本里包含某个串」用 `contains`,别用 `printf | grep -q`**。
脚本普遍 `set -o pipefail`,而 `grep -q` 一命中就退出,写端还在灌管道 →
EPIPE，整条 pipeline 返非 0 —— 「包含」被判成「不包含」。实测对 `unzip -l`
的 21 KB 输出判 200 轮错 6 次，表现是随机报「AAB 缺少 xxx」。

```bash
contains "$entries" 'base/manifest/AndroidManifest.xml' && echo 有
```

**另外两件别依赖 PATH 的事**(见 [AGENTS.md](../AGENTS.md) §6):版本比较用 `_ver_ge`
(纯 bash,`"10" > "9"` 也判得对),递归找文件用 `$FIND`(绝对路径的 GNU find)——
Windows 自带的 `sort.exe` / `find.exe` 会抢 PATH,而它们不认 `-V` / `-delete`,
会让「挑最高版本」「清理临时候选」这类动作**静默失效**。

**为什么必须显式转,不能靠 Git Bash 的自动转换**:平时 Git Bash 会把 POSIX 路径自动
转成 Windows 路径再交给原生程序,但这个转换**可以被关掉**
(`MSYS_NO_PATHCONV=1` + `MSYS2_ARG_CONV_EXCL=*` —— WorkBuddy 的沙箱就设了这两个)。
关掉之后 bash 自带命令照样认 `/e/...`,而 `adb.exe` / `git.exe` 全都不认。
**所以「原生程序不认 `/e/...`」是条件成立的** —— 你自己的 Git Bash 窗口里其实认,
但在沙箱/部分 CI 里不认,报错还会指错方向(`git -C /e/...` 会让人以为仓库坏了)。

## 脚本

### `devices.sh` — 连接并列出设备

```bash
bash tools/devices.sh
```

对目录里的两台设备(电视 + Pico)逐个 `adb connect`,然后打印状态表。
日常开工第一条命令。

### `install-agent-skills.sh` — 把技能集合安装到用户级 / 项目级目录

```bash
bash tools/install-agent-skills.sh                  # 默认 profile=core -> ~/.agents/skills
bash tools/install-agent-skills.sh --profile tv     # 换集合
bash tools/install-agent-skills.sh --list           # 列出 profile / agent 及数量
bash tools/install-agent-skills.sh --check          # 只检查，不写盘
bash tools/install-agent-skills.sh --uninstall      # 移除本脚本管理的链接/副本
```

`~/.agents/skills` 是 Agent Skills 的标准位置，Codex / pi / VS Code Copilot /
Cursor 都会发现它。装一次，这台机器上的所有 Android 项目都能用。需要 Claude Code /
Gemini / Antigravity 时加 `--agent`；路径在 `.agents/skills.config.json` 里。

跨平台差异：

- WSL / Linux / macOS 用符号链接；
- Windows 原生先试目录 junction（`mklink /J`，不需要管理员），失败再试 `ln -s`，
  都失败则退化成副本（目录里有 `.easyandroid-skill` 标记，重跑脚本会刷新）；
- **WSL 和 Windows 的 `$HOME` 不是一个目录**。在 WSL 里跑默认装到 WSL home，
  Windows 侧 agent 看不到；要用 Git Bash 跑，或用 `--target` 指到 Windows 的
  `~/.agents/skills`。

同名技能已存在且不是本脚本建的链接/副本时**拒绝覆盖**；`--force` 也只替换
链接或本脚本的副本，不会删真实目录。

### `update-agent-skills.sh` — 从上游同步技能集合

```bash
bash tools/update-agent-skills.sh             # 同步到工作树 + 更新 lock
bash tools/update-agent-skills.sh --dry-run   # 只拉上游，不写盘
bash tools/update-agent-skills.sh --check     # 上游有变化时退出码 1
```

按 `.agents/skills.config.json` 的 `sources` 克隆上游默认分支，按 `include` /
`exclude` 挑技能，复制到 `.agents/skills/<name>/`（带许可证），并把每个技能的
repository + commit 写进 `.agents/skills-sources.lock.json`。上游删除的技能会被
移除；本地技能（`localSkills`）不动。

GitHub Actions 每周一跑一次，但**只创建待审 PR**，不直接改 `main`。

### `skills_config.py` — 技能配置解析 / 校验

一般不用直接调；`install-agent-skills.sh`、`update-agent-skills.sh` 和
`verify-all.sh` 共用它。需要手工排查时：

```bash
python3 tools/skills_config.py validate          # 配置 / lock / 目录 / profile 自洽
python3 tools/skills_config.py skills --profile core
python3 tools/skills_config.py agent-path --agent codex --scope user
```

校验点包括：frontmatter `name` 是否等于目录名、`description` 是否非空、上游技能
是否有许可证、lock 与 config 的 source / repository / license 是否一致、目录集合
是否等于 `localSkills` + lock 里的技能。

### `png-rowpitch.py` — 从截图量「文字行距」(判断字号/行高有没有真的变)

```bash
python3 tools/png-rowpitch.py <截图.png> [起始y] [结束y]
python3 tools/png-rowpitch.py --selftest        # 不碰设备
```

**为什么需要它**:`字号变没变`用肉眼看不住,用文件大小也判不出来 —— 在电视上实测
被坑过两次(把「功能键行的字变大」当成终端字号变了;把「前后画面内容不同」当成
字号变了)。只有「**先控住内容,再量行距**」是硬判据:值一样就是没变。

输出三个数:`文字行数` / `平均行距(px)` / `文字块总高(px)`。

自己解 PNG(本机没有 PIL/numpy),只支持 8 位色深 + 5 种扫描线滤波。
`--selftest` 现场造几张已知行距的图再量回来,已接进 `verify-all.sh` 的构建段 ——
**它的判据是数,它自己错了就会得出相反结论**,所以每次推送都验。

### `new-app.sh` — 新建独立工程

```bash
bash tools/new-app.sh <AppName> <package.id>
bash tools/new-app.sh MyPlayer com.example.myplayer
```

以 `template/` 为模板生成 `apps/<AppName>/`,并完成:

- 替换包名(`namespace` / `applicationId` / 源码目录结构)
- 设置 `rootProject.name` 和 `app_name`
- 清掉构建产物与旧 `local.properties`
- 根据 `$ANDROID_HOME` 重新生成 `local.properties`(Windows 上自动转成本机路径格式)
- 生成 README 骨架
- 检查 `applicationId` 与已有工程是否冲突

约定见 [../docs/06-app-conventions.md](../docs/06-app-conventions.md)。

> 应用专属的 SDK / manifest 脚本随应用放在 `apps/<App>/` 下;`tools/` 只保留通用工具。

### `handoff-app.sh` — 把孵化好的应用交付到业务仓库

```bash
bash tools/handoff-app.sh <App> --check                         # 只审计
bash tools/handoff-app.sh <App> --out /tmp/export                # 先导出看效果
bash tools/handoff-app.sh <App> --target ../OrzMusic --prefix clients/android
```

`apps/` 是**孵化区**:应用在这里创建、跑通、验收,然后交给它自己的仓库迭代。
交付时有一批东西在孵化区是「仓库根提供的」、到了业务仓库必须自带,这个脚本负责:

- **审计**:`gradlew` 的 git mode 是不是 `100755`、脚本有没有 CRLF、
  有没有把 `local.properties` / 密钥 / 构建产物提交进去、代码有没有 `source ../../tools/...`
- **导出**:按 `git archive HEAD:apps/<App>` 只带 tracked 文件
- **补齐**:生成 `version.properties`(初始版本继承仓库根)、`CHANGELOG.md` 骨架、
  `signing-manifest.txt`(只搬这个应用的指纹)、`docs/migration-from-easyandroid.md`(含人工清单)
- **改写文档**:`../../docs/*.md` → EasyAndroid 的绝对 URL,`../../tools/...` → `$EASYANDROID/tools/...`,
  并在 README 顶部说明「设备脚本不在本仓库」

它**不会**替你做 CI workflow、tag 命名空间、secrets、文档单一来源和真机复验 ——
这些在生成的 migration 文档里列成清单。做法与理由见
[../docs/12-client-repos.md](../docs/12-client-repos.md)。

### `ui-dump.sh` — 触发应用自截图并拉回 PNG

```bash
bash tools/ui-dump.sh <applicationId>                # 默认设备 = PICO_ADDR
bash tools/ui-dump.sh <applicationId> "$TV_ADDR"     # 指定设备
bash tools/ui-dump.sh <applicationId> --launch       # 先拉起应用
```

给 `FLAG_SECURE` 设备(如 Pico 4)用的 —— 那种设备 `screencap` 只能抓到纯白图。
要求应用集成了 debug 自截图钩子(`apps/<App>/app/src/debug/`),
原理见 [../docs/07-debug-ui-capture.md](../docs/07-debug-ui-capture.md)。

取图有两条路径,脚本自动选择:Android ≤10 直接 `adb pull` 外部目录;
**Android 11+ 上 shell 读不了 `/sdcard/Android/data/`**,改用
`adb exec-out run-as <pkg> cat files/ui-dump.png`。

### `gen-keystore.sh` — release 签名凭据:生成 / 查看 / 导出 / 导入 / 核对

```bash
bash tools/gen-keystore.sh                       # 首次生成(已存在则拒绝)
bash tools/gen-keystore.sh --status              # 路径 / 别名 / 指纹 / 有效期(不打印密码)
bash tools/gen-keystore.sh --add-alias <AppName> # 给单个应用加一把专用密钥(推荐)
bash tools/gen-keystore.sh --manifest            # 对仓里 signing-manifest.txt 自检指纹
bash tools/gen-keystore.sh --manifest --write    # 更新那个文件(加了别名之后跑)
bash tools/gen-keystore.sh --drill <凭据包>      # 恢复演练:临时目录里真跑一遍导入 + 核对指纹
bash tools/gen-keystore.sh --drill f --record --label "在哪"   # 记日期 + 位置进 manifest
bash tools/gen-keystore.sh --scan [目录]         # 扫出所有密钥材料副本(改名/换扩展名也躲不掉)
bash tools/gen-keystore.sh --export [文件]       # 导出单个自包含凭据包 → 存密码管理器 / CI Secret
bash tools/gen-keystore.sh --push-secret         # 直接把凭据包写进仓库的 Actions secret
bash tools/gen-keystore.sh --import <文件>       # 换机器 / 灾后恢复(先验后写,会核对指纹)
bash tools/gen-keystore.sh --verify-against <apk># 本机密钥与某个已发布 APK 是不是同一把
bash tools/gen-keystore.sh --force               # ⚠️ 覆盖重建 = 换签名,老用户升不了级
```

产出 `tools/keystore/release.jks` + 仓库根 `keystore.properties`(都已 gitignore)。
密码默认随机 28 位,只落进 properties,不打印到控制台。

**多应用:同一个 `.jks` 里每个应用一个别名**,而不是所有应用共用一把 ——
同签名下的应用可互信(能取得对方 `signature` 级权限保护的组件),
而分开的代价只是多一个别名(仍然只备份一个文件)。
已发布过的应用不要改别名(等于换签名)。

**为什么需要密钥**:AGP 默认产出的 `app-release-unsigned.apk` **装不上设备**,
要发正式版 APK 就得有 release 密钥。它等同私钥 ——
丢 = 已装机应用永远无法升级,泄露 = 别人能以你的名义发版。

没有密钥时工程也能构建(只是产出 unsigned 包),
因为 `app/build.gradle.kts` 是「找到 `keystore.properties` 才配 `signingConfig`」。

> ⚠️ 核对指纹时别用眼睛比:`keytool` 是大写带冒号,`apksigner` 是小写无冒号。
> 用 `--verify-against` / `--manifest` / `--drill`,它们归一化后机械比对。
>
> **凭据本体不能入库,但 `signing-manifest.txt`(只有指纹)可以,而且应该** ——
> `release-apk.sh` 会查它:签名不在清单里就直接拒绝发布。
>
> ⚠️ **凭据包不要用「终端粘贴」当传输方式**:Linux 终端规范模式单行上限 4096
> (`MAX_CANON`)。导出默认折行 76 列就是为这个 —— 折行后实测完整无损;
> 单行长行会被静默截断(探针会认出来并提示)。文件传输没有这个限制。
>
> **从聊天/邮件里粘回来的文本可以直接验。** 解析器宽容处理折行、发送者、
> 时间戳、末尾粘在负载上的「已读」、BOM/CRLF;但**验证是严格的** ——
> 完整解压 + 确认 tar 里有 `release.jks` 和 `keystore.properties`,不是只看格式。
> 截断或被改动会明确报出来。实测覆盖了 7 种粘贴形态(含折到 20 列)。
>
> **备份会悄悄过期**,所以除了「存」还得能「验」:
>
> | 问题 | 命令 |
> |---|---|
> | 这份备份**能恢复**吗? | `--drill <凭据包> --record` |
> | 本机这把**对不对**? | `--manifest` |
> | 我到底**有几份副本**? | `--scan` |
>
> `--scan` 比内容哈希,所以改名、换扩展名、去掉扩展名都躲不掉;
> **任何多出来的副本都算失败**(会进 `verify-all.sh`)。
> 实测靠它发现 `--push-secret` 每次都在 `.tmp/` 漏一份完整凭据包。
>
> 存哪儿 / 什么能入库 / 怎么保证半年后还找得到,
> 见 [../docs/06-app-conventions.md](../docs/06-app-conventions.md#签名凭据存哪儿--什么能入库什么不能)。

### `release-apk.sh` — 构建正式版 APK / AAB 并挂到 Release

> 服务于**孵化期**的应用(还在 `apps/` 里)。应用交付后,正式包由业务仓库自己构建。

```bash
bash tools/release-apk.sh <version>                          # 构建 APK,产物落 dist/
bash tools/release-apk.sh <version> --upload                 # 顺便上传到 GitHub Release
bash tools/release-apk.sh <version> --with-debug             # 额外附上 debug 包(带自截图钩子)

# 商店出包(只构建一个应用,同时出 AAB)
bash tools/release-apk.sh <version> --app <AppName> --format both
```

关键点:**它不用当前工作区构建**,而是在临时 git worktree 里 checkout 那个 tag ——
Release 附件必须能从 tag 复现。

产物校验**不再写在本脚本里**:它调用 `tools/easyrelease.sh`,由
[EasyRelease](https://github.com/EasyIndie/EasyRelease) 的 `android/` 模块统一判
(包名 / 版本 / 非 debuggable / debug 钩子 / ABI / targetSdk / 签名指纹 / AAB 结构与
jarsigner)。签名指纹从 `signing-manifest.txt` 的 `app.<App>` → `alias.<alias>` 取。

`--format aab|both` 会额外跑 `bundleRelease`。**它一定也会出 APK** —— AAB 里的清单
是 protobuf,`aapt2` 读不了,版本/包名/ABI 要从同一版本的 APK 取。

### `easyrelease.sh` — 把产物校验委托给公共库

```bash
bash tools/easyrelease.sh verify --apk dist/<App>-<version>.apk \
     --app <App> --version <version> --code <code> [--aab ...]
bash tools/easyrelease.sh home     # 只看它用的是哪份 EasyRelease 检出
```

- 定位顺序:`$EASYRELEASE_DIR` → `.tmp/easyrelease/<tag>`(不存在就浅克隆一次;
  `.tmp/` 已 gitignore)。固定 tag 写在脚本顶部(`EASYRELEASE_TAG`),升级改那一行。
- 本仓库只做**翻译**:应用名 → `signing-manifest.txt` 里的期望指纹;
  要拦的 debug 钩子(`UiDumpReceiver`)也是本仓库的约定,不是公共库的。
- Windows 上自动注入两样东西,让公共库的脚本能跑 Git Bash:
  `EASYRELEASE_PATH_HELPER=win_of`(原生工具不认 POSIX 路径)、
  apksigner shim(`java -jar lib/apksigner.jar`,绕开 `.bat` 对 `JAVA_HOME` 的硬校验)。
- 离线时先克隆一份、设 `EASYRELEASE_DIR=<路径>` 即可。

> **判据只有一份**:新增「该拒绝什么」的规则,改 EasyRelease;本仓库只保留
> 商店政策这类自己的判断(渠道 targetSdk 门槛、32 位 ABI、商店资料 TODO)。

> ⚠️ release 包与 debug 包签名不同,同一台设备上换装要先 `adb uninstall`。
> debug 包之间同理:各环境的 `~/.android/debug.keystore` 是各自生成的,换环境构建后
> 装包照样会撞 —— 这是**有意保留**的,别去「统一」,取舍见
> [../docs/06-app-conventions.md](../docs/06-app-conventions.md) 的「debug 凭据」一节。

### `store-preflight.sh` — 上架前静态自检(不联网)

```bash
bash tools/store-preflight.sh <version>                # 所有渠道
bash tools/store-preflight.sh <version> --target play  # Google Play
bash tools/store-preflight.sh <version> --target cn    # 国内商店
```

只查**机器能查的**硬阻塞。分两半:

- **产物级**(包名 / versionName·code / 非 debuggable / debug 钩子 / 签名指纹 /
  AAB 结构与 jarsigner):交给 `tools/easyrelease.sh`(即 EasyRelease),
  与本仓库发版、与交付后业务仓库的 CI 完全同一套判据;
- **商店政策**(`com.example.*` 黑名单、渠道 targetSdk 门槛、32 位 ABI、
  APK 体积、`store/*.md` 的 TODO):留在本地。

人工项(隐私政策/软著/备案/截图)在 `apps/<App>/store/*.md` 里,有 `TODO:`
会提示但不判失败。

门槛可用环境变量覆盖(商店政策每年变,不用改脚本):

```bash
PLAY_MIN_TARGET_SDK=36 CN_MIN_TARGET_SDK=30 bash tools/store-preflight.sh <version>
```

完整说明见 [../docs/11-publishing.md](../docs/11-publishing.md)。

### `release.sh` — 发版(推荐入口,一条命令)

版本号从提交信息推导,CHANGELOG 自动生成,CI 接手出包。**日常发版只需要它。**

```bash
bash tools/release.sh             # 推导 → 写 CHANGELOG → 提交 → 打 tag → 推
bash tools/release.sh --dry-run   # 先看将要发生什么(一个字节都不改)
bash tools/release.sh --check     # 只校验(提交规范 / 工作区干净 / 已推送)
bash tools/release.sh --title "…" # 覆盖自动生成的版本标题
bash tools/release.sh --as patch  # 强制段位(该发但推导说不用发时)
bash tools/release.sh --version 1.0.0
bash tools/release.sh --no-verify        # 跳过构建自检
bash tools/release.sh --check-commits    # 只校验提交信息规范(CI 里跑的就是它)
bash tools/release.sh --backfill         # 从所有 tag 重建 CHANGELOG.md
```

段位推导:`feat`→MINOR,`fix`/`perf`→PATCH,`!`/`BREAKING CHANGE`→MAJOR
(`0.x` 阶段升 MINOR),其余类型不发版。完整约定见
[docs/06-app-conventions.md](../docs/06-app-conventions.md#发版流程)。

> 提交信息里 `type(scope)!: 描述` 的 `!` 是**不兼容变更**的标记,会传染版本号,
> 所以别随手加。类型列表(规范里可用的):
> `feat` `fix` `perf` `docs` `refactor` `test` `style` `ci` `build` `chore`。

---

### `tag-release.sh` — 打发布 tag(tag 名 = version.properties 的 version)

> 这是**机制层**:只保证「tag 名 == version.properties 的 version」。
> 日常发版用上面的 [`release.sh`](#releasesh--发版推荐入口一条命令),它会调这个脚本。

```bash
bash tools/tag-release.sh --check          # 只校验,不改动任何东西(可放 CI)
bash tools/tag-release.sh --bump patch     # 把 version 涨一格(major|minor|patch)
bash tools/tag-release.sh                  # 校验 + 构建自检 + 打 tag + 推送
```

**为什么需要它**:本仓库出现过 tag=`0.0.1` 而 APK 里 `versionName=0.1.0` 的漂移。
tag 名只能来自 [`version.properties`](../version.properties),脚本把这条约束变成机械检查:
工作区是否干净、是否已推送、`apps/` 与 `self-test/` 下有没有残留版本字面量,
以及**构建出来的 APK 里的 `versionName` 是不是就是那个版本**(它内部会跑
`verify-all.sh --build-only`)。

默认会跑构建自检(约 1~2 分钟)。已经单独跑过 `verify-all.sh` 时用 `--no-verify` 跳过。

完整约定见 [../docs/06-app-conventions.md](../docs/06-app-conventions.md#版本号)。

### `verify-all.sh` — 工具链自检

```bash
bash tools/verify-all.sh                # 仓库自检 → 环境 → 构建 → Pico → 电视 → 汇总
bash tools/verify-all.sh --build-only   # 只验仓库自检 + 环境 + 构建(不需要设备)
bash tools/verify-all.sh --skills-only  # 只验 CI 配置 + Agent Skills(不碰 JDK/SDK/设备)
```

构建/设备段会自动找 `self-test/*/selftest.properties` 或 `apps/*/selftest.properties` 标记的自检应用;
没有标记就跳过这两段,不会硬编码某个应用。

换机器、升级 SDK 之后跑一次就知道有没有坏。设备不在线会自动跳过并标 SKIP,
不算失败,所以 CI 上也能跑。缺什么(比如 Windows 上没装 JDK/SDK)会明确列出来。

第一段 **0/4 仓库自检**只读 `.github/workflows/*.yml` 和 `.agents/` 下的技能配置,
零外部依赖、毫秒级,查三件「坏了也不报错」的事:action 主版本是否已升到跑 Node 24
的版本(旧版本只会让 GitHub 刷 warning,不挡 CI,最容易积压)、`runs-on` 是否写成了
`-latest`(换镜像时**无声**改变构建环境)、Agent Skills 的 config / lock / 目录是否
互相对得上。期望值写死在脚本里是**有意的闸门** —— 要升 action 或升 runner 就得
改那张表,改的时候即是显式决策。新引入外部 action 时同步登记进 `_min_action_major`。

### `device-status.sh` — 设备状态一次性报告

```bash
bash tools/device-status.sh                          # 默认 TV
bash tools/device-status.sh "$PICO_ADDR"             # 指定设备
bash tools/device-status.sh "$TV_ADDR" <package.id>   # 顺带查某个包
```

一次输出:型号 / 系统 / ABI → 目标包是否安装及版本 → 当前前台 → 最近崩溃 → 当前界面全部文案。

全部是纯文本,**不消耗多模态 token**。写自动化或排查问题时先跑这个。
(Pico 上最后一段「界面文案」会失败,那是系统限制,见 docs/04。)

### `pico-panel.sh` — 给 Pico 的 2D 面板定向注入按键/触摸

```bash
bash tools/pico-panel.sh <pkg> awake                  # 拉起应用 + 保持头显不睡
bash tools/pico-panel.sh <pkg> display                # 只打印解析出的面板 displayId
bash tools/pico-panel.sh <pkg> key   KEYCODE_DPAD_DOWN
bash tools/pico-panel.sh <pkg> tap   800 300
bash tools/pico-panel.sh <pkg> swipe 800 700 800 200 300
```

**为什么需要它**:Pico 给每个应用建一个独立虚拟 display,而 `adb shell input` 默认打到
display 0(`com.pvr.vrshell`)—— 所以裸 `input keyevent` **到不了你的应用**,而且不报错。
必须加 `-d <该应用的 displayId>`,那个 id 还**每次启动都变**。脚本负责现取 id、
校验面板是不是 `state ON`(头显睡了会静默失败),并在失败时给出提示。

原理与实测数据见 [../docs/04-pico4-notes.md](../docs/04-pico4-notes.md#输入必须定向到应用自己的虚拟-display)。

> 验证有没有送达:**不要看命令是否报错**,要对比前后两张自截图。
> 若被丢弃,`logcat` 里会有 `Dropping key targeting non-focused display`。

### `tv-install.sh` — 装到 TCL 电视

```bash
bash tools/tv-install.sh apps/<App>/app/build/outputs/apk/debug/app-debug.apk
LABEL=双端演示 TV=192.0.2.11:5555 bash tools/tv-install.sh <apk>   # 手动指定
```

**为什么需要它**:TCL 在固件里封掉了 `adb install`(`INSTALL_FAILED_VERIFICATION_FAILURE`),
唯一可用通道是 TGuard 的图形化安装器。脚本用 `adb input keyevent` + `uiautomator dump`
模拟走完那条路径,不消耗多模态 token。

**耗时约 60~80 秒**(按键批量化 + 位置缓存后,比最初实现快一倍)。
装完会**自动启动并截一张图**(调 `ui-dump.sh`),所以一次命令就能同时确认
「装好了」和「长这样」。用 `--no-shot` 关掉,`--shot-out <path>` 改输出路径。

需要 aapt2 读 APK 信息(脚本自动找 `aapt2` 和 `aapt2.exe`)。**没装 Android SDK 的
机器上 aapt2 是可选的**:用环境变量手动给元信息即可,

```bash
PKG=<package.id> VER=0.0.1 ACTIVITY=<package.id>.MainActivity \
  bash tools/tv-install.sh apps/<App>/app/build/outputs/apk/debug/app-debug.apk
```

(PKG 必须给;VER 缺省则跳过装后版本校验;ACTIVITY 缺省则装完不自动启动。)

需要高频迭代时优先用 Pico —— 它接受普通 `adb install`,只要 2~3 秒。

完整背景见 [../docs/03-tcl-tv-sideload.md](../docs/03-tcl-tv-sideload.md)。

变量:

| 变量 | 默认 | 说明 |
|---|---|---|
| `TV` | `192.0.2.11:5555` | 设备 serial |
| `LABEL` | 从 APK 里读 `application-label` | 在安装列表里匹配的标签 |

### `pico-usb.sh` — Pico 重启后恢复无线调试

```bash
bash tools/pico-usb.sh        # USB 线插在本机
```

Pico 的 `persist.adb.tcp.port` 写不进去(需 root),所以**每次重启后**都要重新
`adb tcpip 5555` 一次。这个脚本做这件事,约 10 秒。

Windows 原生上直接用当前 adb.exe;WSL2 上自动找 `tools/platform-tools/adb.exe`
(WSL2 没有 USB 总线,这一步必须由 Windows 侧 adb 完成)。

日常规避:**别关机,用待机**,adbd 不会重启。

见 [../docs/02-adb-multi-device.md](../docs/02-adb-multi-device.md#pico-的规避方式)。

### `fetch-platform-tools.sh` — 拉 Windows 版 platform-tools

```bash
bash tools/fetch-platform-tools.sh
```

**WSL2 上必需**(给 `pico-usb.sh` 用)。Windows 原生上通常**不需要** ——
你本地的 adb 本来就是 adb.exe,脚本会直接复用;只有机器上完全没装
platform-tools 时才需要拉一份。产物落在 `tools/platform-tools/`(**已 gitignore**,不入库)。

---

## 前置条件

### 设备地址配置

脚本不硬编码任何设备地址。第一次用先建本地配置(已 gitignore):

```bash
cp tools/device.env.example tools/device.env
# 编辑填入你的设备地址
```

| 变量 | 说明 |
|---|---|
| `TV_ADDR` | 电视 serial,如 `192.0.2.11:5555` |
| `PICO_ADDR` | 第二台设备 |
| `ADB` | 覆盖 adb 可执行文件路径(默认自动解析,一般不用设) |
| `ANDROID_SDK_DIR` / `ANDROID_HOME` | SDK 位置(构建类脚本用;Windows 上也会自动探测 `%LOCALAPPDATA%\Android\Sdk`) |
| `EASYANDROID_TMP` | 覆盖临时目录(默认:Windows 上仓库 `.tmp/`,Linux 上 `/tmp`) |
| `WINADB` | Windows 版 adb 路径(WSL2 上 USB 引导用,自动探测) |
| `WINADB_PORT` | Windows 侧 adb server 端口(仅 WSL2 需要错开,默认 `15037`) |

统一由 [`_common.sh`](_common.sh) 载入,所以换设备不用改代码。

### 其他

| | 要求 |
|---|---|
| adb | 自动解析:`$ADB` > `tools/platform-tools/` > 系统 PATH |
| JDK 17 | `tv-install.sh` / 构建需要。`JAVA_HOME` 优先,否则去常见安装位置找(含 Windows 的 `C:\Program Files\Eclipse Adoptium\jdk-17*`);找到就 export,子进程 gradlew 也认 |
| aapt2 / apksigner | `$ANDROID_HOME/build-tools/<版本>/`,脚本自动找。调 `apksigner` 走 `bt_run`(它是 `.bat`,会硬校验 `JAVA_HOME`) |
| Python 3 | 解析 `uiautomator` 的 XML(`python3` 或 `python` 都行) |

## 为什么 WSL2 还需要一份 Windows 版 adb

WSL2 **没有 USB 总线**(`/dev/bus/usb` 不存在,也没有 `usbip` 内核模块),
插在 Windows 上的设备 WSL 看不见。

所以「USB 引导 Pico」这一步必须由 **Windows 侧** 的 adb 完成。
Windows 那份固定跑在 **15037** 端口 —— 因为 `.wslconfig` 是 `networkingMode=mirrored`,
两边共享 localhost,抢同一个 5037 会起不来。

Windows 原生环境没有这个问题(只有一个 adb,直接用默认端口)。

详见 [../docs/02-adb-multi-device.md](../docs/02-adb-multi-device.md#-核心坑wsl2-mirrored-网络下只能有一个-adb-server)。

| `play-publish.sh` | 上传 AAB 到 Google Play 轨道（委托 EasyRelease `play-publish`） |
| `play-listing.sh` | 更新 Google Play 商店详情与图片（委托 EasyRelease `play-store-listing`） |
