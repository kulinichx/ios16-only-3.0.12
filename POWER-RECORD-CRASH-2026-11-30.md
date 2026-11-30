# 耗电记录页面切换闪退修复（2026-11-30）

## 实机证据

用户报告 `Dopamine-rh-rc9-6898006.tipa` 在 iPhone 14 Pro / iOS 16.6 上进入耗电记录立即闪退。核对的源码为 `689800680152a6063a1e7869c487ca3c39ecec5c`。

用户提供 2026-11-30 09:01:26、09:01:33、09:06:33 三份 Dopamine IPS，均为 iPhone15,2 / iOS 16.6 (20G75)，App UUID 相同。三份均为主线程 SIGABRT，异常回溯一致：

`UITableView Invalid_Number_Of_Rows_In_Section` → `endUpdatesWithContext:` → `DOLowPowerScheduleController refreshStatus` → `viewWillAppear:` → `DOPowerScheduleController selectPage:` → `pagePanned:`。

因此本次异常已定位到自有页面刷新逻辑。日志原文、SHA256 和提取的回溯仅保存在忽略目录 `.local-backups/power-tab-crash-20261130/`，不提交包含设备信息的 IPS。

## 原因与修改

`Application/Dopamine/UI/Settings/DOLowPowerScheduleController.m` 的 `refreshStatus` 先替换整个运行状态，随后独立更新状态区和历史区。状态区更新或仅为文字高度执行 `beginUpdates/endUpdates` 时，数据源已经暴露新的历史条数，但历史区还没有执行行数更新，触发 UIKit 对全表的一致性检查。

修改为先读取当前表格状态行数和可见状态单元格，再切换数据快照；把状态区、历史区需要重载的分区合并到一次表格更新事务。只有文字变化时继续更新原单元格和高度，保留已有控件、时间选择和滚动行为。

本次只修复用户报告的自有 UI 问题，不修改低电量执行器、耗电采样、保存格式、历史数据、玻璃主题或 ZQBB 底层代码。

## 验证

- 修改前工作区补丁、暂存补丁、XPF 补丁及未提交文件已备份到 `.local-backups/power-tab-crash-20261130/`。
- Windows 全量测试：223 项，202 通过、0 失败、21 跳过。Apple 原生和 UIKit 测试在 Windows 跳过，不能计为通过。
- 最终针对性测试：106 项，97 通过、0 失败、9 跳过；`git diff --check` 通过。
- 真实 UIKit 夹具新增隐藏页面重新进入时状态行数与历史条数同时变化、状态文字与历史条数同时变化、结束记录及清空历史场景。执行真实页面方法，仅替换文件和后台 I/O。
- 构建工作流增加可选 `verify_power_ui` 输入，在独立 macOS 15 / Xcode 16.4 / iOS 18.5 模拟器任务中执行已有 UIKit 流程。此平台不能替代 iOS 16.6 实机验收。

云端运行、安装包和实机复验结果待完成后补记。延续原授权推送构建，安装包暂不下载。
