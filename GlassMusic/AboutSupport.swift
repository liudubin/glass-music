import SwiftUI
import UIKit

// MARK: - 更新日志

struct VersionLog: Identifiable {
    let id: String
    let version: String
    let title: String
    let features: [String]
    let fixes: [String]
}

enum ChangelogStore {
    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.10"
    }

    static let logs: [VersionLog] = [
        VersionLog(
            id: "0.1.10",
            version: "0.1.10",
            title: "圣诞主题 + 性能优化",
            features: [
                "设置页滑动优化：5 张分组卡片的 Liquid Glass（glassEffect）改成静态半透明填充、置顶栏的 ultraThinMaterial 改成静态渐变 —— 不再滚动时每帧重算模糊/折射",
                "飘雪速度可调：主题模式里「圣诞飘雪」下面新增「飘雪速度」滑杆（0.3× ~ 2.5×，默认 1.0×）",
                "飘雪改用真正的六角雪花晶体：大粒（半径 3.2pt 以上）是 6 条主臂 + 两段 60° 分枝的雪晶，带缓慢自转；小粒是圆点，不再全是圆点",
                "飘雪性能：雪花形状改成预生成单位路径 + Canvas 上下文变换复用（原来每帧每片都重建 18 段 Path）、flake 参数缓存、数量 93→71、帧率 30→25fps —— 播放中滑动不再掉帧",
                "修复「点设置闪退」：真因是 SwiftUI 的 ViewBuilder 类型爆炸——设置页 body 的 VStack 里塞了几张超大卡片（一张卡就有二十来个 if 子块），拼出来的 TupleView<…> 类型嵌套极深；真机主线程栈只有 1MB，运行时解析这个类型名（swift_getTypeByMangledName）递归到爆栈（EXC_BAD_ACCESS / SIGSEGV）。把设置页的卡片、卡片内的每一组行都拆成独立的 @ViewBuilder 属性，每个 ViewBuilder 只保留 2~3 个子块",
                "圣诞主题：「主题模式」里新增「圣诞」主题色（松绿 → 莓红渐变、金色高亮）和「圣诞」图标风格；新增「圣诞飘雪」开关，主页 / 搜索 / 音乐库 / 我的 四个页面飘雪（「减弱动态效果」开启时只显示静态薄雪）",
                "主题色现在能在设置里直接选了：之前 9 套预设色只能靠取色器自定义，现在「主题模式」里有完整的预设色板",
                "「与其他音频同时播放」开启时，若其他 App（如抖音）也在出声，灵动岛 / 锁屏会显示对方、点它跳到对方——这是 iOS 的规则。现在起播时会主动向系统声明正在播放，尽量让灵动岛归属 Glass；设置页也补了这条说明。想 Glass 独占灵动岛，关掉这个开关即可",
                "统一列表间距：歌曲 / 榜单 / 搜索结果 / 歌单 / 队列行的行内间距和行间隙改用同一套数值（之前各页面各写一套：榜单行 10、歌曲行 12、歌单页 3、队列页 4、搜索页用系统默认 11）",
                "修复「歌只播几分钟就切下一首」：部分第三方音源拿不到完整版时会返回一个几十秒的试听片段地址，之前 App 不检查就照播。现在第三方音源、QQ、酷狗返回的地址都会验一下文件大小，是片段就弃用并换下一个来源；连续 3 首都拿不到完整版时停止自动跳过，并提示去「设置 → 音源与音质」检查音源或改播放来源",
                "切歌更快：当前歌稳定出声后，提前在后台解析下一首的播放地址；播到下一首时直接起播，省掉「播完 → 联网解析 → 起播」之间的空白（随机 / 循环模式都按实际顺序预解析，改音质或队列后自动作废重算）；锁屏 / 灵动岛封面的等待不再挡在起播前面，改为后台补齐后刷新",
                "更新安装包自动清理：下载的 IPA 在系统分享面板关闭后自动删除；每次启动、开始新下载前也会清掉 Documents/Updates 里残留的安装包；「缓存清理 → 临时文件」的统计与清理也包含它",
                "设置页重新设计：返回键、标题和搜索框固定在顶部磨砂头部（内容从下方滚过，不再滚到状态栏里）；分组小标题前加小图标（中性灰）；行尾状态文字（版本号 / 已开启等）改成小胶囊；卡片圆角与间距统一调整；设置页默认不使用琥珀色：选中态、滑块、开关统一为中性色（开关：primary 轨道 + 系统背景色圆钮）；若在「主题模式 → 自定义强调色」里设置了自定义色，设置页的选中态、滑块与开关轨道会跟随自定义强调色",
                "封面图改用自建加载器 CoverImageLoader：内存缓存（NSCache，按目标像素档位）、后台按显示尺寸下采样（不再把 1000px+ 原图整张解码给 46pt 的小封面）、同一 URL 的并发请求合并；列表滚动、切换页面时同一张封面不再反复下载/解码",
                "日志写盘改为后台队列批量追加（每 0.6 秒或攒满 64 条写一次，一次打开文件批量写入），并把日志目录缓存起来；日志调用不再在调用线程（往往是主线程）做 open/stat/write",
                "玻璃加载动画（GlassLoader）隐藏时不再常驻：搜索框、搜索页顶部、发现页搜索框里的加载指示改成按需出现（原来用 opacity(0) 藏在视图树里，repeatForever 动画会一直跑）",
                "背景氛围的柔光从 blur(100)/blur(110) 的大半径高斯模糊改成径向渐变，肉眼效果一致，省掉每帧的离屏模糊计算",
            ],
            fixes: []
        ),
        VersionLog(
            id: "0.1.9",
            version: "0.1.9",
            title: "内置长青SVIP音源",
            features: [
                "内置「长青SVIP音源 v1.2.0」音源脚本（BuiltInSources/changqing-svip.js），首次启动自动加入自定义音源列表并启用；可在音源管理里查看 / 开关 / 删除（删除后不再自动出现）",
                "「自定义音源 → 导入」支持 MusicFree 插件订阅清单（{\"plugins\":[{\"name\",\"url\",\"version\"}]}，如元力音源订阅链接）：自动逐个下载插件脚本并加入为 MusicFree 插件；粘贴文本 / 本地文件 / 远程链接三种方式都支持"
            ],
            fixes: []
        ),
        VersionLog(
            id: "0.1.8",
            version: "0.1.8",
            title: "排行榜背景回到深色",
            features: [],
            fixes: [
                "排行榜详情页取消整页的封面主色渐变背景，背景回到纯深色；只保留封面大图底部渐隐到深色的自然过渡（液态玻璃歌曲行、名次、开关新样式等其它 0.1.7 的改动保留）"
            ]
        ),
        VersionLog(
            id: "0.1.7",
            version: "0.1.7",
            title: "开关重新设计",
            features: [
                "设置里的开关换成自定义液态玻璃样式：开启时是琥珀渐变轨道 + 白色圆钮（带琥珀对勾、柔光），关闭时是半透明灰轨道 + 灰叉，切换带回弹和轻微触感",
                "应用到设置页的开关行（如「封面高刷新率」「底栏显示文字」等）、「我的」页外观面板与播放器设置里的开关"
            ],
            fixes: [
                "修复图标裁剪仍会把相邻图标边角带进来的残留：裁剪先严格裁在图标矩形内再在方形区域居中（多出来的留白保持透明），并把图标矩形的余量从 6px 收到 1px（「我的」页的播放历史 / 自定义字体等卡片图标不再有碎片）",
                "排行榜详情页头图与页面背景的过渡再调自然：渐变起点改为按头图底边的实际位置计算（不同机型自适应），头图底是纯深色、下沿才开始出现封面主色并逐渐淡回深色，不再出现分界线"
            ]
        ),
        VersionLog(
            id: "0.1.6",
            version: "0.1.6",
            title: "命名统一为 Glass",
            features: [
                "代码与资源标识统一改名：Beans* / beans.* → Glass* / glass.*（类型名、函数名、UserDefaults 键、通知名、日志目录 GlassLogs、Documents 下的 GlassShare / GlassLyricBackground / GlassWallpapers；文件改名 GlassApp.swift / GlassEqualizer.swift / GlassLogger.swift）",
                "新增 LegacyMigration：首次启动时把旧版 beans.* 的 UserDefaults 数据一次性迁到 glass.*，并把旧目录改名，老用户的设置、账号、收藏、歌单、播放状态等都保留"
            ],
            fixes: []
        ),
        VersionLog(
            id: "0.1.5",
            version: "0.1.5",
            title: "排行榜详情渐变更顺",
            features: [],
            fixes: [
                "排行榜详情页封面大图与页面背景的交界处做了渐变过渡：头图底部渐隐的底色与页面深色底完全衔接，封面主色渐变改从封面下沿开始再淡回深色，不再出现一条横向硬边"
            ]
        ),
        VersionLog(
            id: "0.1.4",
            version: "0.1.4",
            title: "设置页图标重设计 + 图标裁剪修复",
            features: [
                "排行榜详情页（网易云 / QQ / 酷狗）的整页背景改成按榜单封面主色做的顶部→底部渐变，歌曲行改用液态玻璃卡片（透出整页渐变）",
                "设置页的 18 个图标全部重新设计成同款可爱风格（账号登录 / 平台显示 / 主题模式 / 动态壁纸 / 封面高刷新率 / 底栏排序 / 音源与音质 / 播放设置 / 均衡器 / 备份与恢复 / 更新日志 / 检查更新 / 问题反馈 / 投喂 / 诊断与日志 / 缓存清理 / 免责声明 / 运行环境），跟随所选图标风格切换（KT猫·黏土 / 可爱黏土 / 软糖3D / 哆啦A梦）；选「系统符号」时仍是 SF Symbols"
            ],
            fixes: [
                "修复「图标风格」预览 / 「我的」页快捷卡片把相邻图标裁进来（边缘带一条别人图标）的问题：裁剪区改成每个图标自己的包围盒，并在方形区域内居中显示",
                "补齐哆啦A梦图标总表缺失的资源描述文件，选中「哆啦A梦」风格后快捷卡片、设置按钮、风格预览都能正常显示",
                "修复排行榜详情页（网易云 / QQ / 酷狗）看不到名次的问题：名次数字原来用主题色，在深色详情页里几乎和背景同色；改成浅色（前三名琥珀金、其余半透明白）",
                "更新弹窗更及时：启动后的检查从 2.5 秒提前到 0.15 秒，检查完立即弹窗；启动时被别的系统弹窗挡住会每秒重试直到弹出；应用没被杀掉时，回到前台会静默重查一次（30 秒去抖），前台每 5 分钟也会自动再查——新版本发出来后切回 App 就会弹窗，不必杀后台重进"
            ]
        ),
        VersionLog(
            id: "0.1.3",
            version: "0.1.3",
            title: "图标去背景 + 主题按钮换图标",
            features: [
                "所有自定义图标重做成透明底（绿幕重绘后抠图），底栏、「我的」页快捷卡片、设置按钮都不再带奶油方底",
                "图标风格：KT猫·黏土 / 可爱黏土 / 软糖3D / 哆啦A梦 / 系统符号（去掉液态玻璃、极简线条、圆润双色）；新增「哆啦A梦」蓝猫风格一整套（4 个 Tab + 6 个功能图标，同样透明底）",
                "「我的」页右上角的主题切换按钮也配上了同风格的月亮图标（KT猫抱月亮 / 笑脸月亮 / 软糖月亮 / 哆啦A梦抱月亮）"
            ],
            fixes: []
        ),
        VersionLog(
            id: "0.1.2",
            version: "0.1.2",
            title: "修复底栏图标黑块",
            features: [],
            fixes: [
                "修复 iOS 26 系统底栏（tabItem）里自定义图标显示成黑色方块、文字也不显示的问题：改为每套风格 × 4 个 Tab 各用一个「原色渲染」的图标资源，选项卡文字恢复显示；图标风格切换继续即时生效",
                "iOS 26 以下的自绘胶囊底栏保持不变"
            ]
        ),
        VersionLog(
            id: "0.1.1",
            version: "0.1.1",
            title: "KT 猫风格图标，还能自己选",
            features: [
                "换用新的可爱图标：底部四个 Tab（主页 / 搜索 / 音乐库 / 我的）用上 KT 猫软糖黏土风格的圆角奶油底贴纸图；「我的」页的音乐收藏 / 播放历史 / 自定义字体 / 账号与登录四张卡片与设置按钮同步换新",
                "设置 → 外观与界面 → 图标风格：可在「KT猫·黏土 / 可爱黏土 / 软糖3D / 液态玻璃 / 极简线条 / 圆润双色 / 系统符号」7 种风格之间切换，点一下立即生效",
                "切换同时作用于底部 Tab 图标、「我的」页四张快捷卡片图标和设置按钮；单图标（@1x/@2x/@3x）与图标总表资源都保留在 Assets.xcassets 里"
            ],
            fixes: []
        ),
        VersionLog(
            id: "0.1.0",
            version: "0.1.0",
            title: "版本号重置为 0.1.0",
            features: [
                "版本号重新起算：从 2.1.x 改为 0.1.0（首个公开测试版）"
            ],
            fixes: []
        ),
        VersionLog(
            id: "2.1.31",
            version: "2.1.31",
            title: "去掉排行榜「全部」按钮",
            features: [],
            fixes: [
                "首页排行榜去掉右上角的「全部(4) ⌄」展开 / 收起按钮，横滑卡直接展示该平台前 10 个榜单"
            ]
        ),
        VersionLog(
            id: "2.1.30",
            version: "2.1.30",
            title: "修复更新弹窗不即时弹出",
            features: [],
            fixes: [
                "发现新版本的弹窗改用系统 UIAlertController 从最顶层控制器弹出：播放页 / 设置页 / 任何 sheet 盖着时也能立刻弹出来（之前挂在根视图的 SwiftUI alert 被盖住就弹不出，且不会重试，只能杀后台重进）",
                "启动 2.5 秒检查更新若遇网络未就绪（失败），回到前台时会自动再查一次；同一版本本次启动只弹一次，不再重复打扰",
                "已挂起的更新弹窗在回到前台时补弹"
            ]
        ),
        VersionLog(
            id: "2.1.29",
            version: "2.1.29",
            title: "资料卡细节调整",
            features: [],
            fixes: [
                "「我的」页资料卡小调整；播放器设置里「后台保活」相关文案保持不变"
            ]
        ),
        VersionLog(
            id: "2.1.28",
            version: "2.1.28",
            title: "搜索页再设计",
            features: [
                "搜索页默认页重排：去掉和右上角胶囊重复的分段平台条；「热搜榜」做成一张玻璃卡（标题 + 平台名放在卡片顶部，两栏榜单 1–10 / 11–20）",
                "「热门歌单」从横滑条改成两列大封面网格（最多 6 个，带歌单名与首数），把页面下方填满，不再留大片空白",
                "加载态在热搜卡片里改用紧凑声波"
            ],
            fixes: []
        ),
        VersionLog(
            id: "2.1.27",
            version: "2.1.27",
            title: "首页与搜索页布局重设计",
            features: [
                "首页「推荐」区重排：每日推荐改成全宽主卡（大号日期 + 标题 + 首曲封面缩略图），私人漫游 / 心动模式两张半宽卡并排",
                "搜索页顶部平台切换从圆形 Logo 改成「Logo + 平台名 + 箭头」胶囊，一眼知道当前搜的是哪个平台",
                "搜索页热搜从流式标签改为两栏热搜榜：序号 + 词条，前三名彩色圆标，卡片包在一个玻璃面板里"
            ],
            fixes: []
        ),
        VersionLog(
            id: "2.1.26",
            version: "2.1.26",
            title: "「我的」页布局重设计",
            features: [
                "资料卡重排：头像（点击换头像，长按可恢复账号头像）+ 昵称 / 会员标 / 账号状态 + 专属 ID 胶囊（点击复制）+ 底部三项统计（听歌时长 / 最近播放 / 音乐收藏），已登录平台标签保留在卡片内",
                "快捷入口改为 2×2 卡片：音乐收藏、播放历史、自定义字体、账号与登录，每张卡片带图标、标题与实时副标题（收藏 / 历史首数、字体状态、账号状态）",
                "去掉右上角单独的波形换头像按钮（改由头像上的相机角标承担）；页面底部补回「Glass Music · 仅供学习交流」署名"
            ],
            fixes: []
        ),
        VersionLog(
            id: "2.1.25",
            version: "2.1.25",
            title: "恢复首页左对齐",
            features: [],
            fixes: [
                "取消首页文字居中，区块标题「排行榜 / 推荐 / 推荐歌单」、推荐卡片、榜单卡片、每日推荐歌曲卡、歌单广场卡片全部恢复左对齐"
            ]
        ),
        VersionLog(
            id: "2.1.24",
            version: "2.1.24",
            title: "插件搜索超时与错误展示",
            features: [],
            fixes: [
                "第三方插件搜索超时从 8 秒放宽到 16 秒（海外接口首包常要 3~10 秒，之前被误判超时并丢弃运行时）；取流超时 12 秒",
                "搜索页多个音源并存时也会显示每个音源各自的错误（之前只在仅有一个音源时显示），失败原因同时写进诊断日志"
            ]
        ),
        VersionLog(
            id: "2.1.23",
            version: "2.1.23",
            title: "首页文字居中",
            features: [],
            fixes: [
                "首页文字改为居中对齐：区块标题（排行榜 / 推荐 / 推荐歌单）、推荐卡片（每日推荐 / 私人漫游 等）、榜单卡片、每日推荐歌曲卡、歌单广场卡片的文字全部居中；「全部(4)」展开按钮浮在标题行右侧"
            ]
        ),
        VersionLog(
            id: "2.1.22",
            version: "2.1.22",
            title: "自适应高刷",
            features: [
                "圆形封面和黑胶旋转在支持的设备上最高可达 120 帧，升温时降至最高 60 帧，低电量模式或关闭高刷时最高 30 帧",
            ],
            fixes: []
        ),
        VersionLog(
            id: "2.1.21",
            version: "2.1.21",
            title: "优化播放功耗与半屏设置滚动",
            features: [
                "封面旋转可选最高 60 或 30 帧，设备过热时暂停装饰动画"
            ],
            fixes: [
                "减少空闲刷新和歌词重绘，避免播放过程中反复保存整条队列",
                "修复半屏滑动设置选项时面板自动展开的问题，仍可拖动顶部横条展开",
                "修复切歌时旧进度回写和锁屏恢复播放后静音保活未停止的问题"
            ]
        ),
        VersionLog(
            id: "2.1.20",
            version: "2.1.20",
            title: "去掉封面占位图标",
            features: [],
            fixes: [
                "无封面地址时不再显示波形占位图标，只保留玻璃底色（播放器大封面的提示文字不受影响）"
            ]
        ),
        VersionLog(
            id: "2.1.19",
            version: "2.1.19",
            title: "修复缓存清理后仍有残留",
            features: [],
            fixes: [
                "清理「诊断日志」后不再立即写回一条日志文件，避免刚清完又显示几 KB",
                "清理「首页与详情数据」改为同步删除，立刻归零（之前异步删除，界面马上读还是旧值）",
                "清理后 0.6 秒再重测一次，规避 URLCache 磁盘统计的短暂滞后"
            ]
        ),
        VersionLog(
            id: "2.1.18",
            version: "2.1.18",
            title: "下载胶囊与首页头部",
            features: [],
            fixes: [
                "下载进度改为单行小胶囊：图标 + 百分比 + 已接收 / 总大小，进度直接铺在胶囊底色里，不再显示文件名和独立进度条",
                "首页顶部的平台图标、头像和右侧两个小按钮从 44pt 缩到 38pt"
            ]
        ),
        VersionLog(
            id: "2.1.17",
            version: "2.1.17",
            title: "封面加载改为声波",
            features: [],
            fixes: [
                "封面加载中的占位从系统转圈改为动态声波（所有封面统一大小）；账号切换、登录、音源测试、网页登录里的最后几个转圈也一并换成声波，App 内不再有系统转圈"
            ]
        ),
        VersionLog(
            id: "2.1.16",
            version: "2.1.16",
            title: "声波下拉刷新与后台保活",
            features: [
                "所有等待动画统一为动态声波（「减弱动态效果」开启时保持静态）：首页 / 音乐库的下拉刷新、区块加载、搜索框内、封面加载中的占位、账号切换 / 登录 / 音源测试的小转圈全部替换系统转圈",
                "播放器设置新增「后台保活」开关（默认关）：切到后台后即使没在播放也保持 App 运行，不丢页面状态；靠循环一段无声音频实现，不影响别的 App 出声，耗电会略有增加"
            ],
            fixes: []
        ),
        VersionLog(
            id: "2.1.15",
            version: "2.1.15",
            title: "下载横幅缩小",
            features: [],
            fixes: [
                "下载进度横幅改为紧凑小胶囊：宽度随内容、最宽 270pt，字号与进度条都缩小一档，不再压住首页标题区"
            ]
        ),
        VersionLog(
            id: "2.1.14",
            version: "2.1.14",
            title: "缓存清理逐项化",
            features: [
                "设置页「缓存清理」改为逐项列表：网络响应与图片 / 首页与详情数据 / 诊断日志 / 临时文件各自显示内存与磁盘占用，可单独清理；底部「清理全部缓存」与刷新按钮",
                "运行环境补充界面尺寸与设备标识"
            ],
            fixes: []
        ),
        VersionLog(
            id: "2.1.13",
            version: "2.1.13",
            title: "下载进度显示",
            features: [
                "新增下载进度：下载歌曲 / 榜单「下载全部」/ 应用内下载更新包时，顶部出现进度横幅，显示当前文件、百分比、已接收大小和批量进度（第几首 / 共几首），多个任务同时进行时标注 +N"
            ],
            fixes: []
        ),
        VersionLog(
            id: "2.1.12",
            version: "2.1.12",
            title: "播放器设置实时预览修正",
            features: [],
            fixes: [
                "打开播放器设置时自动切到歌词页（关闭后恢复原样）：日志证实字号 / 行距 / 发光 / 倾斜这些设置都正确传到了播放页，但之前设置面板挡着的正是封面页，歌词类设置的变化根本看不到",
                "修复播放器设置面板滑动掉帧：面板打开时暂停播放页的光晕 / 封面旋转 / DJ 动画和 5Hz 进度刷新（面板不需要这些），字号 / 颜色 / 进度条样式等静态设置仍实时预览"
            ]
        ),
        VersionLog(
            id: "2.1.11",
            version: "2.1.11",
            title: "排行榜重设计与加载动画调整",
            features: [
                "首页排行榜改为横向封面卡轮播：榜单封面 + 底部渐变上的名称 / 更新频率 + 左上名次胶囊（前三名强调色），右上「全部 / 收起」展开更多榜单；不再是带序号的列表",
                "榜单详情页（网易云 / QQ / 酷狗）每首歌前加名次：前三名强调色、其余弱化，像一张真正的榜单",
                "播放器设置改为半屏面板（可上拖到全屏）：设置开着时播放页在下面继续渲染，改字号 / 颜色 / 进度条 / 按钮样式 / 封面风格都能实时看到效果；半屏时还能直接点播放页切歌、暂停来对比",
                "榜单 / 今日推荐 / 歌单详情页恢复参考版式：全宽封面从下部渐隐、白色标题叠在封面上、其下是随机 / 播放 / 下载一行；页面为深色观感，背景仍跟随自定义壁纸（压暗处理），取消 2.1.10 的拼贴和过渡带"
            ],
            fixes: [
                "加载指示不再循环动画：声波占位改为静态剪影（整页 / 列表 / 卡片上的都是），只保留「加载中…」文字，不再有转圈或呼吸",
                "修复搜索页网易云没有「热门歌单」：原接口 /api/top/playlist 已下线（返回 404），改用 /api/playlist/list",
                "修复首页下拉刷新后加载动画一直不结束：刷新任务被取消（例如下拉时点开了播放页）或平台切换时没有复位加载态，现在任何退出路径都会结束加载；刷新超时 / 取消都会写进日志"
            ]
        ),
        VersionLog(
            id: "2.1.10",
            version: "2.1.10",
            title: "倍速面板、加载动画与首页刷新",
            features: [
                "加载动画换成 Glass Music 自己的声波柱（五根胶囊围绕中线呼吸，相位错开），替换各页的系统转圈；搜索框 / 列表尾部用小尺寸，缓冲时播放页标题旁也有一个；「减弱动态效果」下显示静态波形",
                "搜索页热搜下方新增「热门歌单」横滑封面卡（按当前平台取网易云 / QQ / 酷狗的热门歌单），填满原来空着的下半屏，点开即进歌单"
            ],
            fixes: [
                "修复倍速面板 0.75x / 1x 点不中：真机日志证实顶部弹出时这两格被屏幕上方的层盖住、点按从未到达 App；「更多」面板改为从底部弹出，按钮加宽",
                "修复首页下拉刷新一直转圈：刷新加 15 秒总时限，接口卡住时保留现有内容并结束刷新；三个平台的网络请求加 30 秒总时长上限（之前只有空闲超时，慢速滴流响应会让转圈停不下来）",
                "详情页大图到列表之间加连续的深色过渡带，标题区与播放键不再像贴在壁纸上"
            ]
        ),
        VersionLog(
            id: "2.1.9",
            version: "2.1.9",
            title: "榜单页跟随自定义背景与更新源简化",
            features: [
                "榜单 / 今日推荐 / 歌单详情页背景改为跟随全局自定义壁纸与背景色（之前是写死的深黑整页），文字、搜索框与按钮配色跟随主题，浅色模式下也能看清",
                "移除「更新服务器」设置项：检查更新与下载固定走默认服务器，不可用时自动回退 GitHub 官方 Releases",
                "启动 2.5 秒后自动检查更新：发现新版本直接弹窗提示，可一键在 App 内下载安装包（每次启动最多提醒一次，演示 / UI 测试模式不弹）"
            ],
            fixes: [
                "详情页大图头向页面背景渐隐溶合，不再硬切到黑色底；iPad / 大屏下大图宽度封顶",
                "新增音频诊断日志（音频会话、曲目编码与码率、前后台切换、路由与中断），用于排查「切歌后音量变大」「后台播放中断」"
            ]
        ),
        VersionLog(
            id: "2.1.8",
            version: "2.1.8",
            title: "液态玻璃回归与倍速面板修复",
            features: [
                "「默认液态 / Apple 简洁」样式下，卡片、列表与面板恢复 Liquid Glass 实时折射效果（iOS 26）；2.1.5 为了滚动帧率把它全局关掉改成了磨砂材质，导致选了液态样式看到的也全是磨砂面板",
                "我的 → 设置 → 全局 UI 样式新增「液态玻璃实时折射」开关（默认开启）：觉得滑动掉帧时关掉即可换回轻量磨砂材质"
            ],
            fixes: [
                "修复播放页「更多」面板里 0.75x 与 1x 两个倍速按钮点不中：面板改为挂在播放页最顶层，不再被顶部标题 / 提示条盖住；每格点击区域改为整格矩形"
            ]
        ),
        VersionLog(
            id: "2.1.7",
            version: "2.1.7",
            title: "内置默认更新服务器与回退",
            features: [
                "默认更新服务器改为 http://8.163.69.242/glassmusic/update.json，检查更新与本地下载 IPA 都走自己的服务器",
                "更新服务器设置里可随时改为其他地址、切回 GitHub 官方，或一键恢复默认服务器"
            ],
            fixes: [
                "自定义更新服务器不可用时自动回退 GitHub Releases（两方都失败才提示失败并说明原因）"
            ]
        ),
        VersionLog(
            id: "2.1.6",
            version: "2.1.6",
            title: "自定义更新服务器与更新检测修复",
            features: [
                "设置 → 关于与支持 → 更新服务器：可填写自己的更新服务器（JSON）地址，检查更新与本地下载 IPA 都走这个服务器；留空则使用 GitHub 官方",
                "服务器兼容简化 JSON（version / build / ipa_url / notes）与 GitHub Releases 格式（含 assets）",
                "检查更新支持对比构建号：同一版本重新打包（构建号变大）也会提示更新"
            ],
            fixes: [
                "修复软件检测不到更新的问题",
                "检查更新失败时会显示具体原因，方便确认是网络还是服务器配置问题"
            ]
        ),
        VersionLog(
            id: "2.1.5",
            version: "2.1.5",
            title: "标签切换动画进一步调慢与倍速修复",
            features: [
                "底部标签切换动画进一步调慢：缩放回弹过渡约 0.85 秒弹簧，更舒缓"
            ],
            fixes: [
                "修复倍速调节失效：倍速同时写入播放器 defaultRate，缓冲恢复 / 来电结束 / 后台返回 / 切歌后都保持所选倍速（之前会被系统重置回 1.0）",
                "倍速按钮改为两行网格排列（之前只有最左 0.5x 与最右 2x 能点中），每个档位都能切换",
                "Apple Music 播放页的「⋯」菜单直接列出各倍速选项并标记当前倍速",
                "优化所有界面滑动掉帧：卡片与列表不再叠加 Liquid Glass 实时折射效果，改用轻量磨砂材质；卡片阴影收敛",
                "修复「编辑音源」页面（含长脚本编辑器）滑动 / 输入掉帧"
            ]
        ),
        VersionLog(
            id: "2.1.4",
            version: "2.1.4",
            title: "标签切换动画节奏与播放修复",
            features: [
                "底部标签切换动画调慢：缩放回弹过渡更舒缓（约 0.52 秒弹簧）",
                "检查更新支持在 App 内直接下载最新 IPA 到本地（完成后可分享 / 保存 / 用签名工具打开）",
                "播放器设置新增「后台播放」开关（默认开启）：锁屏 / 切到其他 App 时继续播放"
            ],
            fixes: [
                "修复 Apple Music 按钮样式下中间暂停键向下偏移 14pt、放大 5% 的错位问题",
                "修复倍速按钮过宽被裁掉导致 1.75x / 2x 无法点击；倍速显示更精确（1.25x / 1.75x）",
                "修复听歌时长不准：只统计真正出声的时间（缓冲 / 暂停不计），后台与锁屏播放也能准确累计",
                "优化播放器设置界面滑动卡顿：设置页独立全屏呈现，卡片不再叠加 Liquid Glass 实时效果",
                "修复切换自定义头像后，主页 / 详情页 / 我的头像不实时更新的问题",
                "修复标签切换动画的编译错误（泛型类型中的静态存储属性）"
            ]
        ),
        VersionLog(
            id: "2.1.3",
            version: "2.1.3",
            title: "标签切换动画防闪修复",
            features: [
                "底部标签切换改为轻微缩放入场动画（不再改变页面透明度）"
            ],
            fixes: [
                "修复切换标签时页面瞬间发白 / 变暗（看起来像闪一下）的问题",
                "首次加载标签时同样只做轻微缩放入场；从播放页 / 设置页等全屏页面返回不会重复动画"
            ]
        ),
        VersionLog(
            id: "2.1.2",
            version: "2.1.2",
            title: "标签切换动画与稳定性修复",
            features: [
                "底部标签切换新增柔和过渡动画：页面内容淡入、上浮并轻微缩放（约 0.34 秒弹簧）"
            ],
            fixes: [
                "修复切换标签时页面短暂空白 / 变暗（像闪一下）的问题：不再在切换瞬间重置页面透明度",
                "修复播放进度 / 歌词偶尔不刷新；封面预取不再重复下载，开始播放最多等待约 0.45 秒",
                "修复底部标签栏排序、长按菜单与滑动返回的若干边界问题",
                "修复清理缓存 / 详情缓存写回竞态与缓存大小重复统计；进入后台时立即保存累计听歌时长",
                "更新检查跳过预发布版本，检查更新可正确识别正式发行版"
            ]
        ),
        VersionLog(
            id: "2.1.1",
            version: "2.1.1",
            title: "侧滑返回与细节修复",
            features: [
                "返回动画改为侧滑 + 视差：详情页 / 歌单使用系统原生推入转场，设置 / 播放器 / 自定义字体等全屏页使用双快照视差滑出",
                "二级菜单与弹窗统一使用磨砂玻璃背景（主页 / 搜索 / 音乐库 / 我的 仍保留自定义壁纸）",
                "设置 → 外观与界面新增「底部标签栏排序」，可拖动调整顺序并恢复默认",
                "设置页脚移除 AI 字样；App 图标更新"
            ],
            fixes: [
                "修复返回动画结束时的闪一下（状态栏遮挡 / 下层快照时机 / 收尾淡出）",
                "修复底部标签栏排序「恢复默认」不生效",
                "修复清理缓存按钮只能点击文字才能清理",
                "优化自定义头像：自动压缩到 512px 并缓存，避免大图反复解码卡顿",
                "修复主页缓存并发访问风险；缩短封面等待时间，加快开始播放"
            ]
        ),
        VersionLog(
            id: "2.1.0",
            version: "2.1.0",
            title: "体验优化与自定义增强",
            features: [
                "全新非液态极简渐变 App 图标；启动页去掉封面图，仅保留纯背景",
                "设置 → 外观与界面 → 底部标签栏排序：可拖动调整主页 / 搜索 / 音乐库 / 我的 顺序",
                "「我的」页波形图标可点击自定义头像（长按恢复账号头像）；移除 ID 与交流群入口",
                "内置聆澜音源（LX 脚本），首次启动自动加入并启用，可在「管理导入音源」中管理或移除",
                "投喂页新增赞赏二维码与投喂榜；问题反馈跳转 QQ 1293606314",
                "播放页「更多操作」与账号退出确认改为顶部玻璃面板",
                "设置页新增投喂入口与关于与支持：更新日志、检查更新、诊断与日志、缓存清理、免责声明、运行环境",
                "播放队列行距收紧；平台切换浮层滑动自动收起"
            ],
            fixes: [
                "修复播放时滑动屏幕掉帧（播放进度不再全局 5Hz 重绘）",
                "修复锁屏 / 灵动岛不显示歌曲封面：切歌与播放前预取封面并缓存",
                "修复弹层位置与「清理缓存」无反馈（全局 Toast 窗口 + 后台清理 + 面板内结果提示）",
                "修复使用第三方音源时会员提示重复弹出、内置音源与手动导入重复",
                "修复迷你播放器文字显示不全（紧凑控制按钮与自适应文字），保留上一首 / 下一首",
                "搜索页平台切换按钮改为圆形 Logo 按钮"
            ]
        ),
        VersionLog(
            id: "2.0.3",
            version: "2.0.3",
            title: "界面重做与播放修复",
            features: [
                "全新「我的」界面：个人卡片、听歌时长、音乐收藏、自定义字体入口",
                "设置页重新分组；设置搜索可用；新增音源与音质、播放来源、按网络选择音质",
                "支持导入多个自定义字体并随时切换，可调节全局字号",
                "今日推荐 / 榜单详情页改版：全宽封面、渐隐深色、透明顶栏 + 头像",
                "主页、音乐库、搜索的平台切换浮层改为显示各平台 Logo",
                "新增更新日志、检查更新、问题反馈、诊断与日志、缓存清理、免责声明、运行环境"
            ],
            fixes: [
                "修复网易云歌曲播放失败（eapi 被风控返回 -460，改用 weapi）",
                "修复锁屏与灵动岛不显示正在播放控件和封面",
                "修复歌曲列表行距过大、深色详情页歌名看不清",
                "修复播放器设置展开动画过快、设置搜索失效",
                "修复高刷新率开关无法关闭、自定义强调色未覆盖页面标题"
            ]
        ),
        VersionLog(
            id: "2.0.0",
            version: "2.0.0",
            title: "多平台与自定义",
            features: [
                "支持网易云音乐 / QQ 音乐 / 酷狗音乐多账号同时登录与切换",
                "支持 MusicFree 插件、LX 音源与 HTTP 订阅音源导入",
                "支持自定义壁纸、字体、字号、播放器布局",
                "120Hz 高刷新率优化"
            ],
            fixes: []
        )
    ]

    static var latest: VersionLog? { logs.first }
}

struct ChangelogSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GlassNavigationStack {
            ZStack {
                GlassBackdrop(frosted: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("当前版本 v\(ChangelogStore.currentVersion)")
                            .font(GlassFont.appFont(12, .medium))
                            .foregroundStyle(Color.glassComment)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        ForEach(ChangelogStore.logs) { log in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    Text("v\(log.version)")
                                        .font(GlassFont.appFont(18, .bold))
                                        .foregroundStyle(Color.glassAmber)
                                    Text(LocalizedStringKey(log.title))
                                        .font(GlassFont.appFont(14, .semibold))
                                        .foregroundStyle(Color.glassLabel)
                                    Spacer(minLength: 0)
                                }
                                if !log.features.isEmpty {
                                    ForEach(log.features, id: \.self) { item in
                                        HStack(alignment: .top, spacing: 6) {
                                            Text("·")
                                            Text(LocalizedStringKey(item))
                                        }
                                        .font(GlassFont.appFont(13))
                                        .foregroundStyle(Color.glassSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                if !log.fixes.isEmpty {
                                    ForEach(log.fixes, id: \.self) { item in
                                        HStack(alignment: .top, spacing: 6) {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color.glassAmber.opacity(0.8))
                                                .padding(.top, 3)
                                            Text(LocalizedStringKey(item))
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        .font(GlassFont.appFont(12.5))
                                        .foregroundStyle(Color.glassComment)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background { GlassPane(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .glassScrollIndicatorsHidden()
            }
            .navigationTitle("更新日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 检查更新

struct UpdateChecker {
    static let repoPath = "liudubin/glass-music"
    static let releasePageURL = URL(string: "https://github.com/\(repoPath)/releases")!
    private static let releasesAPI = URL(string: "https://api.github.com/repos/\(repoPath)/releases?per_page=20")!

    /// 内置默认更新服务器（优先 HTTPS 域名；域名 DNS / 证书未就绪时回退到 HTTP IP 地址）。
    /// 2.1.9 起不再提供「更新服务器」设置项：
    /// 检查更新与本地下载 IPA 按顺序尝试候选服务器，失败时自动回退 GitHub 官方 Releases。
    /// 旧版本写入的 glass.update.serverURL 一律忽略。
    static let builtInServerURLString = "https://glassmusic.xin/glassmusic/update.json"
    /// 域名 DNS / 证书尚未就绪时的 HTTP IP 回退地址（也是旧版客户端一直使用的地址）
    static let fallbackServerURLString = "http://8.163.69.242/glassmusic/update.json"

    /// 默认更新服务器候选列表，按顺序尝试
    static var defaultServerURLStrings: [String] {
        [builtInServerURLString, fallbackServerURLString]
    }

    /// 首选默认更新服务器（保留给已有调用方 / 测试）
    static var defaultServerURL: URL? { URL(string: builtInServerURLString) }

    static var defaultServerURLs: [URL] {
        defaultServerURLStrings.compactMap(URL.init(string:))
    }

    struct ReleaseInfo {
        let version: String
        let name: String
        let body: String
        let htmlURL: URL
        /// Release 里的未签名 IPA 资源（用于 App 内直接下载到本地）
        let assetURL: URL?
        let assetName: String?
        /// 从 IPA 文件名解析出的构建号（GlassMusic-61-unsigned.ipa → 61）
        let buildNumber: Int?
    }

    enum CheckResult {
        case update(ReleaseInfo)
        case upToDate
        case failed(String?)

        var failureReason: String? {
            if case .failed(let reason) = self { return reason }
            return nil
        }
    }

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.10"
    }

    /// 解析构建号的整数前缀：`109.1` -> `109`，与 server/publish_update.py 保持一致。
    static func parseBuildNumber(_ raw: String) -> Int {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        let head = trimmed.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return Int(head) ?? 0
    }

    static var currentBuild: Int {
        parseBuildNumber(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "")
    }

    static func checkNow() async -> CheckResult {
        // 按顺序尝试默认更新服务器候选（HTTPS 域名 → HTTP IP）；全部不可用时回退 GitHub 官方 Releases
        var serverErrors: [String] = []
        for server in defaultServerURLs {
            do {
                let release = try await fetchCustomServerRelease(from: server)
                return evaluate(release)
            } catch {
                serverErrors.append("\(server.absoluteString)：\(error.localizedDescription)")
                GlassLogger.shared.log("默认更新服务器失败（\(server.absoluteString)）：\(error.localizedDescription)，尝试下一个候选", level: .error)
            }
        }
        do {
            let release = try await fetchLatestVersionedRelease()
            return evaluate(release)
        } catch {
            if serverErrors.isEmpty {
                GlassLogger.shared.log("检查更新失败：\(error.localizedDescription)", level: .error)
                return .failed(error.localizedDescription)
            }
            let serversText = serverErrors.joined(separator: "\n")
            return .failed("默认更新服务器：\n\(serversText)\nGitHub：\(error.localizedDescription)")
        }
    }

    private static func evaluate(_ release: ReleaseInfo) -> CheckResult {
        if isNewer(release.version, than: currentVersion) { return .update(release) }
        // 同版本但发行版里有更新的构建（例如 2.1.6 重新打包）也算有更新
        if release.version == currentVersion, let build = release.buildNumber, build > currentBuild {
            return .update(release)
        }
        return .upToDate
    }

    static func fetchLatestVersionedRelease() async throws -> ReleaseInfo {
        var request = URLRequest(url: releasesAPI)
        request.timeoutInterval = 15
        request.setValue("GlassMusic/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        guard let list = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw URLError(.cannotParseResponse)
        }
        guard let best = releaseCandidates(from: list).max(by: { isNewer($1.0, than: $0.0) }) else {
            throw URLError(.cannotParseResponse)
        }
        return best.1
    }

    /// 解析 GitHub Releases 风格数组（也用于自定义更新服务器的 GitHub 格式）
    private static func releaseCandidates(from list: [[String: Any]]) -> [(String, ReleaseInfo)] {
        // 只考虑语义化版本 tag（v1.2.3 这种），跳过 ci-latest 等滚动构建
        var candidates: [(String, ReleaseInfo)] = []
        for json in list {
            if (json["draft"] as? Bool) == true { continue }
            if (json["prerelease"] as? Bool) == true { continue }
            let tag = (json["tag_name"] as? String) ?? (json["version"] as? String)
            guard let tag else { continue }
            let version = normalizedVersion(tag)
            guard !version.isEmpty else { continue }
            let html = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? releasePageURL
            var assetName: String?
            var assetURL: URL?
            var assetBuild: Int?
            if let assets = json["assets"] as? [[String: Any]] {
                let picked = ipaAsset(from: assets)
                assetName = picked.name.isEmpty ? nil : picked.name
                assetURL = picked.url
                assetBuild = picked.build
            }
            let info = ReleaseInfo(
                version: version,
                name: json["name"] as? String ?? tag,
                body: json["body"] as? String ?? "",
                htmlURL: html,
                assetURL: assetURL,
                assetName: assetName,
                buildNumber: assetBuild
            )
            candidates.append((version, info))
        }
        return candidates
    }

    /// 从 assets 数组里挑出合适的 IPA：同一个 tag 可能被多次打包，优先带 unsigned、构建号最大的那个
    private static func ipaAsset(from assets: [[String: Any]]) -> (name: String, url: URL?, build: Int?) {
        let ipaAssets = assets
            .filter { (($0["name"] as? String) ?? "").lowercased().hasSuffix(".ipa") }
            .map { asset -> (asset: [String: Any], name: String, build: Int) in
                let name = (asset["name"] as? String) ?? ""
                return (asset, name, buildNumber(fromAssetName: name) ?? 0)
            }
            .sorted { $0.build > $1.build }
        let preferred = ipaAssets.first(where: { $0.name.contains("unsigned") }) ?? ipaAssets.first
        guard let preferred else { return ("", nil, nil) }
        let url = (preferred.asset["browser_download_url"] as? String).flatMap(URL.init(string:))
        return (preferred.name, url, preferred.build > 0 ? preferred.build : nil)
    }

    /// 自定义更新服务器：请求用户填写的 JSON 地址。
    /// 兼容三种格式：① 简化对象；② GitHub Release 对象（tag_name / assets）；③ GitHub Releases 数组。
    static func fetchCustomServerRelease(from url: URL) async throws -> ReleaseInfo {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("GlassMusic/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json, application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let object = try JSONSerialization.jsonObject(with: data)
        if let list = object as? [[String: Any]] {
            guard let best = releaseCandidates(from: list).max(by: { isNewer($1.0, than: $0.0) }) else {
                throw URLError(.cannotParseResponse)
            }
            return best.1
        }
        guard let dict = object as? [String: Any] else { throw URLError(.cannotParseResponse) }
        if (dict["version"] as? String) == nil, dict["assets"] != nil || dict["tag_name"] != nil {
            guard let best = releaseCandidates(from: [dict]).max(by: { isNewer($1.0, than: $0.0) }) else {
                throw URLError(.cannotParseResponse)
            }
            return best.1
        }
        return try simpleRelease(from: dict, fallbackURL: url)
    }

    static func simpleRelease(from json: [String: Any], fallbackURL: URL) throws -> ReleaseInfo {
        func string(_ keys: [String]) -> String? {
            for key in keys {
                if let value = json[key] as? String {
                    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { return trimmed }
                }
            }
            return nil
        }
        func integer(_ keys: [String]) -> Int? {
            for key in keys {
                if let value = json[key] as? Int { return value }
                if let value = json[key] as? Double { return Int(value) }
                if let value = json[key] as? String, let n = Int(value) { return n }
            }
            return nil
        }
        let versionRaw = string(["version", "latest_version", "latestVersion", "tag_name", "tag", "ver"]) ?? ""
        let version = normalizedVersion(versionRaw)
        guard !version.isEmpty else { throw URLError(.cannotParseResponse) }
        var assetName: String? = string(["ipa_name", "ipaName", "asset_name", "assetName", "file"])
        var assetURL: URL? = string(["ipa_url", "ipaUrl", "download_url", "downloadUrl", "url", "ipa"]).flatMap(URL.init(string:))
        var assetBuild: Int? = integer(["build", "build_number", "buildNumber"])
        if let assets = json["assets"] as? [[String: Any]] {
            let picked = ipaAsset(from: assets)
            if !picked.name.isEmpty { assetName = picked.name }
            if picked.url != nil { assetURL = picked.url }
            if picked.build != nil { assetBuild = picked.build }
        }
        if assetName == nil, let url = assetURL { assetName = url.lastPathComponent }
        if assetBuild == nil, let name = assetName { assetBuild = buildNumber(fromAssetName: name) }
        let name = string(["name", "title", "release_name", "releaseName"]) ?? "Glass Music \(version)"
        let body = string(["notes", "body", "changelog", "release_notes", "releaseNotes", "description"]) ?? ""
        let html = string(["page_url", "pageUrl", "html_url", "release_url", "releaseUrl", "homepage"]).flatMap(URL.init(string:)) ?? assetURL ?? fallbackURL
        return ReleaseInfo(
            version: version,
            name: name,
            body: body,
            htmlURL: html,
            assetURL: assetURL,
            assetName: assetName,
            buildNumber: assetBuild
        )
    }

    /// 从 `GlassMusic-61-unsigned.ipa` 这类文件名里解析构建号
    static func buildNumber(fromAssetName name: String) -> Int? {
        let base = (name as NSString).deletingPathExtension           // GlassMusic-61-unsigned
        let parts = base.split(separator: "-")                        // ["GlassMusic", "61", "unsigned"]
        guard parts.count >= 2, let build = Int(parts[1]) else { return nil }
        return build
    }

    static func normalizedVersion(_ tag: String) -> String {
        var s = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        let parts = s.split(separator: ".")
        guard !parts.isEmpty, parts.allSatisfy({ Int($0) != nil }) else { return "" }
        return s
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let av = a.split(separator: ".").compactMap { Int($0) }
        let bv = b.split(separator: ".").compactMap { Int($0) }
        let count = max(av.count, bv.count)
        for i in 0..<count {
            let x = i < av.count ? av[i] : 0
            let y = i < bv.count ? bv[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}

// MARK: - 缓存清理

enum AppCacheManager {
    static func totalSize() -> Int64 {
        var total: Int64 = 0
        let fm = FileManager.default
        // URLCache 的磁盘库位于 Caches 目录内，下面统计目录时已经包含，这里只加内存占用，避免重复计算
        total += Int64(URLCache.shared.currentMemoryUsage)
        if let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
            total += directorySize(caches)
        }
        total += directorySize(fm.temporaryDirectory)
        total += directorySize(UpdatePackageStore.directory)
        // 详情缓存保存在 UserDefaults
        if let data = UserDefaults.standard.data(forKey: "glass.detailSongsCache.v1") {
            total += Int64(data.count)
        }
        return total
    }

    @discardableResult
    static func clear() -> Int64 {
        URLCache.shared.removeAllCachedResponses()
        GlassImageFileCache.removeAll()
        PlayerManager.clearNowPlayingArtworkCache()
        DetailSongsCache.shared.clear()
        DiscoverCache.shared.clear()
        let fm = FileManager.default
        if let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
            removeContents(of: caches)
        }
        removeContents(of: fm.temporaryDirectory)
        removeContents(of: UpdatePackageStore.directory)
        return totalSize()
    }

    static func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }

    // MARK: 分类统计（设置页「缓存清理」逐项显示 + 单独清理）

    enum Category: String, CaseIterable, Identifiable {
        case network = "网络响应与图片"
        case detail = "首页与详情数据"
        case logs = "诊断日志"
        case temporary = "临时文件"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .network: return "globe"
            case .detail: return "square.stack.3d.up"
            case .logs: return "doc.text.magnifyingglass"
            case .temporary: return "clock.arrow.circlepath"
            }
        }

        var subtitle: String {
            switch self {
            case .network: return "接口响应与封面图片（内存 + 磁盘）"
            case .detail: return "歌单 / 榜单详情与首页快照，不含账号与收藏"
            case .logs: return "App 内诊断日志文件"
            case .temporary: return "下载 / 分享产生的临时文件"
            }
        }

        /// 只在某类有数据时可清理
        var clearable: Bool { true }
    }

    struct CategorySize: Equatable {
        var memory: Int64 = 0
        var disk: Int64 = 0
        var total: Int64 { memory + disk }

        var text: String {
            var parts: [String] = []
            if memory > 0 { parts.append("内存 \(formatted(memory))") }
            parts.append(formatted(disk))
            return parts.joined(separator: " · ")
        }
    }

    /// 逐类大小（在后台线程调用）
    static func sizes() -> [Category: CategorySize] {
        var result: [Category: CategorySize] = [:]
        let urlCache = URLCache.shared
        result[.network] = CategorySize(memory: Int64(urlCache.currentMemoryUsage), disk: Int64(urlCache.currentDiskUsage))
        result[.detail] = CategorySize(disk: DetailSongsCache.shared.storageSize())
        result[.logs] = CategorySize(disk: directorySize(GlassLogger.shared.logDirectoryURL))
        result[.temporary] = CategorySize(disk: directorySize(FileManager.default.temporaryDirectory) + directorySize(UpdatePackageStore.directory))
        return result
    }

    /// 只清理某一类；返回清理后的总缓存
    @discardableResult
    static func clear(_ category: Category) -> Int64 {
        switch category {
        case .network:
            URLCache.shared.removeAllCachedResponses()
            GlassImageFileCache.removeAll()
            PlayerManager.clearNowPlayingArtworkCache()
        case .detail:
            DetailSongsCache.shared.clear()
            DiscoverCache.shared.clear()
        case .logs:
            GlassLogger.shared.clear()
        case .temporary:
            removeContents(of: FileManager.default.temporaryDirectory)
            removeContents(of: UpdatePackageStore.directory)
        }
        return totalSize()
    }

    static func directorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize else { continue }
            total += Int64(size)
        }
        return total
    }

    private static func removeContents(of url: URL) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { return }
        for item in items {
            try? fm.removeItem(at: item)
        }
    }
}

// MARK: - 免责声明 & 运行环境

struct DisclaimerText: View {
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue
    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isEnglish ? "· Glass Music is for personal learning and research only. Commercial and illegal use is prohibited." : "· Glass Music 只用作个人学习研究，禁止用于商业及非法用途，如产生法律纠纷与本人无关。")
            Text(isEnglish ? "· Music APIs come from open-source GitHub projects. This app does not store audio. Please support official music services." : "· 音乐 API 来自于 GitHub 开源项目（非官方版 API），本软件不提供任何音频存储服务，如需下载音频，请支持正版！")
            Text(isEnglish ? "· Music copyrights belong to their respective platforms. Glass Music assumes no related legal liability." : "· 音乐版权归各网站所有，本站不承担任何法律责任和连带责任。")
        }
        .font(GlassFont.appFont(12.5))
        .foregroundStyle(Color.glassSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct RuntimeEnvironmentRows: View {
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue
    @AppStorage("glass.uiStyle") private var uiStyleRaw = GlassUIStyle.liquid.rawValue
    @AppStorage("glass.themeMode") private var themeModeRaw = GlassThemeMode.system.rawValue

    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }

    private var deviceModel: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineMirror = Mirror(reflecting: systemInfo.machine)
        return machineMirror.children.reduce("") { identifier, element in
            guard let value = element.value as? Int8, value != 0 else { return identifier }
            return identifier + String(UnicodeScalar(UInt8(value)))
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.10"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
    }

    private var uiStyleTitle: String {
        (GlassUIStyle(rawValue: uiStyleRaw) ?? .liquid).title
    }

    private var themeModeTitle: String {
        (GlassThemeMode(rawValue: themeModeRaw) ?? .system).title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("应用版本", "v\(appVersion) (\(buildNumber))")
            row("设备型号", deviceModel)
            row("系统版本", "iOS \(UIDevice.current.systemVersion)")
            row("系统语言", isEnglish ? "English" : "简体中文")
            row("界面样式", uiStyleTitle)
            row("主题模式", themeModeTitle)
            row("最高帧率", "\(max(UIScreen.main.maximumFramesPerSecond, 60)) Hz")
            let screen = UIScreen.main.bounds
            row("界面尺寸", "\(Int(screen.width)) × \(Int(screen.height)) @\(Int(UIScreen.main.scale))x")
            row("设备标识", "ID \(DeviceIdentity.displayID)")
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(GlassFont.appFont(12.5))
                .foregroundStyle(Color.glassComment)
            Spacer(minLength: 8)
            Text(value)
                .font(GlassFont.appFont(12.5, .medium))
                .foregroundStyle(Color.glassLabel)
                .multilineTextAlignment(.trailing)
        }
    }
}


// MARK: - 投喂

struct DonationSheet: View {
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("glass.language") private var languageRaw = AppLanguage.chinese.rawValue

    private var isEnglish: Bool { languageRaw == AppLanguage.english.rawValue }

    struct Donor {
        let name: String
        let amount: Double
    }

    /// 投喂榜（按金额从高到低）；暂时没有接入线上榜单，默认不展示任何虚假排名
    private let donors: [Donor] = []

    var body: some View {
        GlassNavigationStack {
            ZStack {
                GlassBackdrop(frosted: true)
                ScrollView {
                    VStack(spacing: 18) {
                        Image("DonationQR")
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 300)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(Color.glassComment.opacity(0.14), lineWidth: 0.8)
                            }
                            .padding(.horizontal, 24)

                        Text(isEnglish ? "Thank you for supporting Glass Music" : "感谢投喂 Glass Music")
                            .font(GlassFont.appFont(17, .bold))
                            .foregroundStyle(Color.glassLabel)

                        Text(isEnglish ? "Scan the QR code with WeChat to buy the author a coffee. Voluntary only — all features stay free." : "使用微信扫一扫即可请作者喝杯咖啡；完全自愿，不影响任何功能使用。")
                            .font(GlassFont.appFont(12.5))
                            .foregroundStyle(Color.glassComment)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 28)

                        Button {
                            GlassHaptics.tap()
                            if let url = URL(string: "weixin://") {
                                UIApplication.shared.open(url) { ok in
                                    if !ok { ToastCenter.shared.show("未检测到微信，请直接扫码") }
                                }
                            }
                        } label: {
                            Label(isEnglish ? "Open WeChat" : "打开微信", systemImage: "arrow.up.forward.app")
                                .font(GlassFont.appFont(14, .semibold))
                                .foregroundStyle(Color.glassAmber)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.glassAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .padding(.horizontal, 24)
                        }
                        .buttonStyle(GlassPressButtonStyle(scale: 0.98))

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: "list.number")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.glassAmber)
                                Text(isEnglish ? "Supporters" : "投喂榜")
                                    .font(GlassFont.appFont(15, .semibold))
                                    .foregroundStyle(Color.glassLabel)
                                Spacer()
                                Text(isEnglish ? "Sorted by amount" : "按金额排序")
                                    .font(GlassFont.appFont(11))
                                    .foregroundStyle(Color.glassComment)
                            }
                            if donors.isEmpty {
                                Text(isEnglish ? "No supporters yet — be the first!" : "还没有人投喂，快来成为第一个吧。")
                                    .font(GlassFont.appFont(12))
                                    .foregroundStyle(Color.glassComment)
                            } else {
                                ForEach(Array(donors.enumerated()), id: \.offset) { index, donor in
                                    HStack(spacing: 10) {
                                        Text("\(index + 1)")
                                            .font(GlassFont.appFont(13, .bold))
                                            .foregroundStyle(index == 0 ? Color.glassAmber : Color.glassComment)
                                            .frame(width: 24, height: 24)
                                            .background((index == 0 ? Color.glassAmber : Color.glassComment).opacity(index == 0 ? 0.16 : 0.08), in: Circle())
                                        Text(donor.name)
                                            .font(GlassFont.appFont(13, .medium))
                                            .foregroundStyle(Color.glassLabel)
                                        Spacer()
                                        Text(String(format: "¥ %.2f", donor.amount))
                                            .font(GlassFont.appFont(13, .semibold))
                                            .foregroundStyle(index == 0 ? Color.glassAmber : Color.glassLabel)
                                    }
                                    if index < donors.count - 1 {
                                        Divider().overlay(Color.glassComment.opacity(0.12))
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: 420, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .background { GlassPane(shape: RoundedRectangle(cornerRadius: 20, style: .continuous)) }
                        .glassCardShadow(radius: 8, y: 3)
                    }
                    .padding(.vertical, 18)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .glassScrollIndicatorsHidden()
            }
            .navigationTitle(isEnglish ? "Support" : "投喂")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Done" : "完成") { dismiss() }
                }
            }
        }
    }
}
