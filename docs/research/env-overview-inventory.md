# 各平台如何盘点已装工具与版本

记录日期：2026-12-24。只记官方文档、系统自己的手册、或该工具自己的源码仓库写了什么。不比较优劣，不替规格选嗅探方案。

相关笔记 `docs/research/host-tool-landscape.md`（分支 `research/host-tool-landscape`）记的是包管理器与运行时管理器自己的功能。本笔记只记操作系统层和第一方盘点命令。那份笔记的结论不当作本笔记的证据。

官方页没写的，标成文档未写。公开网页上打不开的手册，也单独记下。

## 判断当前会话在哪一层

PowerShell 7 的 [about_Automatic_Variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables) 写了三个只读变量：

- `$IsWindows`：当前会话在 Windows 上为 `$true`，否则为 `$false`。
- `$IsLinux`：当前会话在 Linux 上为 `$true`，否则为 `$false`。
- `$IsMacOS`：当前会话在 macOS 上为 `$true`，否则为 `$false`。

同一页的 `$PSVersionTable` 含 `OS`（PowerShell 所在操作系统的描述）和 `Platform`（Linux 与 macOS 上的值是 `Unix`；要区分二者看 `$IsMacOS` 与 `$IsLinux`）。

[Windows PowerShell 5.1 的同一主题](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables?view=powershell-5.1) 列出了 `$PSVersionTable`，其中有 `BuildVersion`、`PSEdition`、`PSVersion`，没有 `$IsWindows`、`$IsLinux`、`$IsMacOS`，也没有 `OS`、`Platform`。

POSIX 的 [`uname`](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/uname.html) 默认写出操作系统实现的名字（`-s`）。`-r` 写发行级别，`-v` 写该发行的版本级别，`-m` 写硬件类型。符号的格式由实现定义。

GNU coreutils 的 [`uname(1)`](https://man7.org/linux/man-pages/man1/uname.1.html) 把 `-s` 写成 kernel name，并另有 `-o` 写出 operating system。

Apple 开源的 [`uname.c`](https://github.com/apple-oss-distributions/shell_cmds/blob/b33f386ac431f17d4799b5662f20ff2ddf0773b9/uname/uname.c) 在 `__APPLE__` 下接受 `-amnoprsv`；`-s` 与 `-o` 都走系统名。

WSL 自己的源码在发行版启动时写入环境变量。[`src/linux/init/util.h`](https://github.com/microsoft/WSL/blob/master/src/linux/init/util.h) 定义 `WSL_DISTRO_NAME_ENV` 为 `"WSL_DISTRO_NAME"`，`WSL_INTEROP_ENV` 为 `"WSL_INTEROP"`。[`src/linux/init/config.cpp`](https://github.com/microsoft/WSL/blob/master/src/linux/init/config.cpp) 在初始化实例时 `setenv(WSL_DISTRO_NAME_ENV, DistributionName, 1)`。Microsoft Learn 上已打开的 WSL 页面没有把这两个变量写成检测步骤。

[WSL interop](https://learn.microsoft.com/en-us/windows/dev-environment/wsl-interop) 写：从 WSL 里调用 Windows 可执行文件必须带 `.exe`；那些进程使用 Windows 的 PATH。[wsl.conf](https://learn.microsoft.com/en-us/windows/wsl/wsl-config) 的 `[interop] appendWindowsPath` 默认 `true`，决定 WSL 是否把 Windows PATH 元素追加进 `$PATH`。

在 WSL 会话里，`uname -s` 按 POSIX 写出的是该 Linux 实现的名字。要把这一层和普通 Linux 分开，已打开的第一方材料是上面的 WSL 源码环境变量，以及发行版自己的 `/etc/os-release`（见下一节）。Microsoft Learn 已打开页面没有写用 `/proc/version` 判断 WSL。

## 系统版本从哪里读

### Windows

[`ver`](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/ver) 显示操作系统版本号。文档写它在 Cmd.exe 里受支持，任何版本的 PowerShell 都不支持。同一页写：Windows PowerShell 用 `$PSVersionTable.BuildVersion`；PowerShell 7.x 用 `$PSVersionTable.OS`。

[`systeminfo`](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/systeminfo) 显示计算机和操作系统的详细配置，包括操作系统配置、安全信息、产品 ID 和硬件属性。默认查本机；`/s` 可查远程计算机。

[What version of Windows am I running?](https://learn.microsoft.com/en-us/windows/client-management/client-tools/windows-version-search) 写了这些读法：

- 设置 → 系统 → 关于：Edition、Version、OS Build。
- 命令提示符可运行 `winver` 或 `msinfo32`。
- PowerShell 或命令提示符：`systeminfo | findstr /B /C:"OS Name" /B /C:"OS Version"`。

[`Get-ComputerInfo`](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-computerinfo?view=powershell-7.6) 只在 Windows 上可用，从 Windows PowerShell 5.1 起提供。示例 `Get-ComputerInfo -Property "*version"` 的输出里有 `WindowsVersion`（示例值 `2009`）和 `OsVersion`（示例值 `10.0.19043`）。

[Win32_OperatingSystem](https://learn.microsoft.com/en-us/windows/win32/cimwin32prov/win32-operatingsystem) 的只读属性包括：

- `Caption`：含操作系统版本的一行描述，可本地化。示例 `"Microsoft Windows 7 Enterprise "`。
- `Version`：操作系统版本号。映射到 `OSVERSIONINFOEX` 的主版本与次版本。
- `BuildNumber`：内部版本号，文档写它可比产品发行版本号更精确。

[WMI Tasks: Operating Systems](https://learn.microsoft.com/en-us/windows/win32/wmisdk/wmi-tasks--operating-systems) 写：要判断本机 Windows 版本，用 `Win32_OperatingSystem` 的 `Caption` 与 `Version`。

### WSL 与 Linux

freedesktop.org 的 [`os-release`](https://freedesktop.org/software/systemd/man/latest/os-release.html) 写：`/etc/os-release` 与 `/usr/lib/os-release` 含操作系统识别数据。`/etc/os-release` 优先；它不存在时才退回 `/usr/lib/os-release`。常用字段：

- `NAME`、`ID`：名字与适合脚本的标识，不含版本。
- `ID_LIKE`：与包装和编程接口相近的发行版标识。
- `PRETTY_NAME`：给人看的名字，可含版本。
- `VERSION`、`VERSION_ID`、`VERSION_CODENAME`：版本信息，均为可选。
- `BUILD_ID`：原始安装镜像的标识，可选。

同一页写这些数据由操作系统厂商定义，管理员一般不应改。WSL 里的 Linux 发行版同样可以有这份文件；Microsoft 的 [WSL interop](https://learn.microsoft.com/en-us/windows/dev-environment/wsl-interop) 示例从 Windows 侧执行 `wsl -d Ubuntu-22.04 -- cat /etc/os-release`。

内核发行级别仍可用 POSIX / GNU `uname -r`。GNU `uname -o` 写出 operating system。

### macOS

[Apple 支持：Find out which macOS your Mac is using](https://support.apple.com/en-us/109033) 写：苹果菜单 → 关于本机，窗口里总有当前 macOS 的名称和版本号；要内部版本号，点版本号。

[Apple 支持：Get system information about your Mac](https://support.apple.com/guide/mac-help/get-system-information-about-your-mac-syspr35536/mac) 写：系统设置 → 通用 → 关于，可看 macOS 版本；点版本号可看确切版本；系统报告列出操作系统、应用和内核扩展，含版本、修改日期和位置。

Apple 开源 [CoreFoundation `CFUtilities.c`](https://github.com/apple-oss-distributions/CF/blob/main/CFUtilities.c) 从 `/System/Library/CoreServices/SystemVersion.plist` 读系统版本字典，键名包括 `ProductName`、`ProductVersion`、`ProductVersionExtra`、`ProductBuildVersion`。

Apple 开源 [`uname.1`](https://github.com/apple-oss-distributions/shell_cmds/commit/caa1b1125215d068ebfa6f67b3d0cdc44d33eb18) 的 SEE ALSO 列了 `sw_vers 1`。本次没有打开到 Apple 公开发布的 `sw_vers` 手册全文（`developer.apple.com` 归档路径与 `opensource.apple.com` 上的旧 DarwinTools 路径均未取到）。因此 `sw_vers` 各选项的官方措辞，本笔记不引用第三方手册镜像。

## 命令是否在 PATH 上、版本怎么问

### PATH 本身

[about_Environment_Variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_environment_variables?view=powershell-7.6) 写：`$Env:PATH` 是操作系统查找可执行文件的文件夹列表。Windows 用分号分隔，非 Windows 用冒号。`$Env:PATHEXT` 列出 Windows 视为可执行的扩展名。

### Windows

[`where`](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/where) 显示匹配搜索模式的文件位置。默认搜索当前目录和 PATH 环境变量里的路径。未指定扩展名时，默认追加 PATHEXT 里的扩展名。`/q` 只返回退出码：成功 0，失败 1。

[`Get-Command`](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/get-command) 获取计算机上已安装的命令，包括 cmdlet、别名、函数、脚本和应用程序。`Get-Command *` 包含 PATH（`$Env:PATH`）里的非 PowerShell 文件，命令类型为 Application。Windows PowerShell 5.0 起默认显示 Version 列。`-All` 可列出同名的全部命令。

### POSIX、Linux、macOS、WSL

POSIX [`command`](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/command.html)：`command -v` 写出当前 shell 执行环境里用来调用该名字的路径或命令，但不调用它。经 PATH 找到的可执行工具写成绝对路径。找不到则不写输出，退出状态表示未找到。`command -V` 写出更完整的解释，格式未规定。

Debian [`which(1)`](https://manpages.debian.org/unstable/debianutils/which.1.en.html) 在 PATH 里搜索可执行文件并返回路径。`-a` 打印每个参数的全部匹配路径。手册写：POSIX 已规定 `type` 与 `command -v` 之后，该工具对维护者脚本不再必要，并将从 debianutils 移除。

### 各运行时自己怎么问版本

这些命令问的是当前被调用的那一个可执行文件，不是机器上全部并存版本。

- Python [`-V` / `--version`](https://docs.python.org/3/using/cmdline.html)：打印 Python 版本号并退出。`-VV`（3.6 起）打印更多构建信息。
- Node.js [`-v` / `--version`](https://nodejs.org/api/cli.html)：打印 node 的版本。
- .NET [`dotnet --version`](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet)：打印 `dotnet` 命令所用 SDK 的版本，可能受 `global.json` 影响；仅在已装 SDK 时可用。`dotnet --info` 打印安装与机器环境的详细信息。
- Java [`--version`](https://docs.oracle.com/en/java/javase/23/docs/specs/man/java.html)：把产品版本打到标准输出并退出。`-version`：打到标准错误并退出。

winget 自己的版本用 [`winget --version`](https://learn.microsoft.com/en-us/windows/package-manager/winget/)。WSL 自己的版本用 [`wsl --version`](https://learn.microsoft.com/en-us/windows/wsl/basic-commands)。

## 运行时多版本并存时怎样列出已装版本、哪个在 PATH 上

「哪个在 PATH 上」由上一节的 PATH 查找回答：Windows 用 `where` 或 `Get-Command -All`，POSIX 用 `command -v`，Debian `which -a` 列出全部匹配。PATH 查找只看到当前 PATH 上的可执行文件，看不到未加入 PATH 的安装。

### Python（Windows）

[Using Python on Windows](https://docs.python.org/3/using/windows.html) 写：Windows 不含系统支持的 Python 安装。当前文档把 Python install manager 写成 CPython 团队在 Windows 上的安装方式。

- `py list` 列出已装运行时。`--format=exe` 只显示可执行路径。`--one` 在默认运行时包含于结果时显示默认的那一个。
- `py list --online` 或 `--source=<URL>` 查的是可安装运行时的在线索引。
- 为兼容旧启动器，保留 `--list`、`--list-paths`、`-0`、`-0p`（例如 `py -0p`），输出为旧格式。
- 未指定版本时，`python` 或 `py` 启动默认运行时；有活动虚拟环境时，默认是该虚拟环境。

同一文档把旧的「Python launcher for Windows」标为自 3.14 起弃用。Microsoft Learn 的 [Python on Windows for beginners](https://learn.microsoft.com/en-us/windows/dev-environment/python) 仍写：`py --list` 可看能用的版本；从 python.org 安装的才带 `py`；Microsoft Store 版不含 `py`，应使用 `python3`。Store 的 `python` / `python3` 快捷方式在未安装真正的 Python 时，带参数运行会返回错误码。

### .NET

[`dotnet --list-sdks`](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet) 列出已装 SDK。[`dotnet --list-runtimes`](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet) 列出已装运行时。默认只列与当前 `dotnet` 架构相同的安装。.NET 10 起可用 `--arch` 查另一架构。`dotnet --version` 给出当前命令实际使用的 SDK 版本。

### Debian alternatives

[`update-alternatives(1)`](https://manpages.debian.org/trixie/dpkg/update-alternatives.1.en.html) 维护决定默认命令的符号链接。`--display name` 显示链接组的模式（auto 或 manual）、主链接当前指向、其他可用替代，以及当前已装的最高优先级替代。`--list name` 列出该组全部目标。`--query name` 给出可机器解析的同样信息。`--config`、`--set`、`--auto` 会改链接，属于改机器状态。

### Homebrew 上的多版本

Homebrew 手册 [`brew list --versions`](https://docs.brew.sh/Manpage) 显示已装版本。`--multiple` 只显示装了多个版本的 formula，并隐含 `--versions`。术语里 keg-only 指未链入 Homebrew prefix 的 formula；`opt` 记录是指向当前活动 keg 的符号链接。`brew --prefix` 显示安装路径：macOS ARM 为 `/opt/homebrew`，macOS Intel 为 `/usr/local`，Linux 为 `/home/linuxbrew/.linuxbrew`。

版本管理器（mise、asdf、pyenv、nvm 等）怎样列出已装版本，见另一份笔记；本笔记不重复。

## 包管理器自己怎样列出已装包

### Windows：winget

[`winget list`](https://learn.microsoft.com/en-us/windows/package-manager/winget/list) 列出本机当前已装应用程序，包括经 Windows Package Manager 安装的，以及其他方式安装的。它还会显示是否有可用更新；有更新时同时显示更新版本和更新来源。`--source` 把列表限制在给定来源。`--scope` 按 user 或 machine 过滤。`--details` 给出类似 `show` 的详细输出。别名 `ls`。

[Use WinGet](https://learn.microsoft.com/en-us/windows/package-manager/winget/) 写：`list` 显示已装包；`export` 导出已装包列表。WinGet 随 App Installer 提供，支持 Windows 10 1809（内部版本 17763）及更高。用户首次登录之前，WinGet 可能还不可用。

### Windows：Appx / MSIX

[`Get-AppxPackage`](https://learn.microsoft.com/en-us/powershell/module/appx/get-appxpackage?view=windowsserver2025-ps) 列出用户配置文件里已装的应用包（`.msix` 或 `.appx`）。默认只返回 `Main` 与 `Framework` 类型。`-AllUsers` 列出每个用户账户的包，需要管理员权限。返回对象含包的完整名称。

### Windows：PackageManagement

[`Get-Package`](https://learn.microsoft.com/en-us/powershell/module/packagemanagement/get-package?view=powershellget-2.x) 返回用 PackageManagement 安装的软件包。示例输出列有 Name、Version、Source、ProviderName。`-AllVersions` 显示每个已装版本。文档写的提供程序包括 Bootstrap、NuGet、PowerShellGet。它列出的是该子系统安装的包，文档没有把它写成「本机全部桌面程序」。

### Debian / Ubuntu 系（含常见 WSL 发行版）

[`dpkg-query(1)`](https://manpages.debian.org/trixie/dpkg/dpkg-query.1.en.html) 查询 dpkg 数据库。`-l` 列出 `/var/lib/dpkg/status` 里的包（不含已 purge 的）。`-W` 默认每行是包名与已装版本，制表符分隔。`-s` 显示已装包状态记录。手册写查询操作不应要求 root。

[`apt(8)`](https://manpages.debian.org/trixie/apt/apt.8.en.html) 的 `list` 类似 `dpkg-query --list`，可用 `--installed` 只列已装包。手册写 `apt` 面向交互使用，脚本应优先用 `apt-get`、`apt-cache`。

[`apt-cache(8)`](https://manpages.debian.org/trixie/apt/apt-cache.8.en.html) 写：`apt-cache` 不改系统状态。`policy` 无参数时打印每个源的优先级；有包名时打印该包的优先级选择详情。元数据由 `apt-get update` 一类命令获取，因此可能过期；`apt-cache` 不依赖配置源当前是否可达（例如离线）。`apt-patterns(7)` 写 `apt-cache policy` 输出里 `o=` 是 origin。

`apt update` / `apt-get update` 会从配置的源下载软件包信息，见 [`apt(8)`](https://manpages.debian.org/trixie/apt/apt.8.en.html)。这是另一条命令，不是列出已装包所必需的查询本身。

### Fedora / RPM 系

[DNF Command Reference](https://dnf.readthedocs.io/en/stable/command_ref.html)：包出现在 RPMDB 里即为 `installed`。`dnf list --installed` 列出已装包。`list` 默认不强制同步过期元数据。Metadata Synchronization 一节写：`list` 这类命令在本地已有任意版本的仓库数据时就会使用，不查看是否过期；`--refresh` 可强制同步。非 root 还可用 `--cacheonly`。

当前 Fedora（41 起）默认 DNF5。[DNF5 List Command](https://dnf5.readthedocs.io/en/latest/commands/list.8.html)：`dnf5 list --installed` 只列已装包。`--installed-from-repo=REPO_ID,...` 按安装来源仓库过滤。

[`rpm(8)`](https://rpm.org/docs/latest/man/rpm.8)：`rpm -qa` 按默认格式列出全部已装包。`-q` 查询已装包。`--queryformat` 可改输出格式。

### macOS：Homebrew（非 Apple 系统组件）

Homebrew 手册把 Homebrew 写成安装 Apple 未随 macOS 提供的 UNIX 工具的包管理器，也可在 Linux 上使用。[`brew list`](https://docs.brew.sh/Manpage) 列出全部已装 formulae 与 casks。`--versions` 显示已装版本。`--json` 需配合 `--versions`。[Querying brew](https://docs.brew.sh/Querying-Brew) 写 `brew info --json=v2 --installed` 可做 formula 与 cask 的库存。

Apple 系统报告能列出软件及版本，见上文 macOS 系统版本一节。本次没有打开到 Apple 公开发布的 `pkgutil` 手册，因此不把 `pkgutil --pkgs` 写成已核对事实。

## Windows 上怎样看 WSL 是否可用、有哪些发行版

[Basic commands for WSL](https://learn.microsoft.com/en-us/windows/wsl/basic-commands)：

- `wsl --list --verbose`（或 `wsl -l -v`）列出本机已装 Linux 发行版，含状态（正在运行或已停止）以及该发行版的 WSL 版本（WSL 1 或 WSL 2）。`--all` 列出全部发行版，`--running` 只列正在运行的，`--quiet` 只显示名称。
- `wsl --list --online`（或 `wsl -l -o`）列出可通过在线商店获得的发行版。
- `wsl --status` 显示默认发行版类型、默认发行版、内核版本等一般配置。
- `wsl --version` 显示 WSL 及其组件的版本。
- 从 Bash / Linux 发行版命令行运行时，要把 `wsl` 换成 `wsl.exe`。

[Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install) 同样写用 `wsl.exe --list --verbose` 列出已装发行版并查看各自的 WSL 版本。`wsl.exe --list --online` 列出可供下载的发行版。

[WSL interop](https://learn.microsoft.com/en-us/windows/dev-environment/wsl-interop) 写：不要假定 WSL 存在。未安装时，`wsl.exe` 返回非零退出码并给出错误信息。检测示例：运行 `wsl --status`，退出码为 0 则视为可用；命令抛错则视为未安装；退出码非 0 则视为已安装但不可用。C# 示例还检查 `System32` 下是否存在 `wsl.exe`；并写退出码非 0 的一种情况是已安装但没有注册发行版。

[Troubleshooting WSL](https://learn.microsoft.com/en-us/windows/wsl/troubleshooting) 写：可在提升权限的 PowerShell 里运行 `Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux`，确认「Windows Subsystem for Linux」可选组件是否启用。[Get-WindowsOptionalFeature](https://learn.microsoft.com/en-us/powershell/module/dism/get-windowsoptionalfeature?view=windowsserver2025-ps) 获取 Windows 映像中可选功能的信息；`-Online` 针对本机正在运行的操作系统。

较新的商店版 WSL 与收件箱可选组件不是同一条安装路径。[Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install) 写现在可用一条 `wsl --install` 安装；[basic commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands) 写未安装 WSL 时 `--inbox` 才改装 Windows 组件。因此「可选组件是否启用」和「`wsl --status` 是否成功」是文档里两条不同的检查，本笔记只并列记录。

## 哪些查询必须联网、哪些会改机器状态

下面只根据已打开文档里写明的行为分类。文档没写联网或写盘的，标成文档未写。

### 文档表明读本地、且查询本身不改安装状态

- Windows：`ver`、`systeminfo`（本机）、`winver`、`Get-ComputerInfo`、`Win32_OperatingSystem`、`where`、`Get-Command`、`Get-AppxPackage`、`Get-Package`（文档未写该查询要联网）、`Get-WindowsOptionalFeature -Online`。
- WSL 列表：`wsl --list --verbose`、`wsl --status`、`wsl --version`。文档把 `--online` 单独写成在线商店列表。
- Linux / WSL 发行版：读 `/etc/os-release`、`uname`、`command -v`、`which`、`dpkg-query`、`rpm -qa`、`update-alternatives --display` / `--list` / `--query`。
- 运行时版本：`python --version`、`node --version`、`dotnet --version`、`dotnet --list-sdks`、`dotnet --list-runtimes`、`java --version`、`py list`（未加 `--online`）。
- DNF：`dnf list --installed` 默认不强制同步过期元数据；本地已有仓库数据时 `list` 会使用本地副本。

### 文档表明要访问网络或在线索引

- `wsl --list --online`：列出通过在线商店可获得的发行版。
- `py list --online`：搜索可安装运行时的在线索引。
- `apt update` / `apt-get update`：从配置的源下载软件包信息。
- `dnf ... --refresh`：强制同步全部已启用仓库。
- Homebrew：手册写 `brew install`、`brew upgrade`、`brew tap` 等命令之前可能自动 `brew update`；`HOMEBREW_NO_AUTO_UPDATE` 可关掉这种自动更新。`brew list` 本身的手册条目没有写必须联网。

### 文档表明查询可能提示、刷新或显示需对照远端的信息

- `winget list`：文档写会显示是否有可用更新及更新来源；选项里有 `--accept-source-agreements`、`--disable-interactivity`、`--proxy`。文档没有写「只列出已装版本、不显示更新」的开关。离线时 `list` 的具体行为，已打开页面未写。
- `dnf list --available`、`--upgrades` 依赖 DNF 所知的仓库数据；过期策略见上。

### 会改机器状态（不属于只读盘点）

- `wsl --install`、`--update`、`--set-version`、`--set-default`、`--unregister`、`--shutdown`、`--terminate`。
- `Enable-WindowsOptionalFeature`、安装或卸载软件。
- `update-alternatives --config` / `--set` / `--auto`。
- `apt install` / `upgrade`，`dnf install` / `upgrade`，`brew install` / `upgrade` / `update`。
- Python install manager 的 `py install`；文档还写：一个运行时都没装时，启动命令会尝试安装所请求的版本。
- `Get-Package -ForceBootstrap`：文档写它会迫使 PackageManagement 自动安装包提供程序。

### 权限

- `Get-AppxPackage -AllUsers` 与查询其他用户的包需要管理员。
- WSL 故障排除页写确认可选组件时用提升权限的 PowerShell。
- `dpkg-query` 手册写查询不应要求 root。

## 本次未能从第一方公开页核对的事实

- Apple 公开发布的 `sw_vers(1)` 手册全文：本次打开的 Apple 支持页、Apple 开源 `uname.1` 与 CoreFoundation 源码都没有给出该命令的选项说明。
- Apple 公开发布的 `pkgutil`、`system_profiler` 手册全文：未打开到。系统报告能列软件，来自 Apple 支持页。
- Microsoft Learn 已打开的 WSL 文档没有写 `WSL_DISTRO_NAME`、`WSL_INTEROP`；这两项只在 WSL 源码里核对到。
- Microsoft Learn 已打开页面没有写用 `/proc/version` 或内核字符串判断 WSL 1 / WSL 2。
- `winget list` 在完全离线时是否仍能列出已装版本：已打开文档未写。
- Scoop、Chocolatey 不是本次打开的系统自带或操作系统厂商文档，未记。
- 各 Linux 发行版是否都提供 `lsb_release`：未打开 LSB 或各发行版手册，未记。
