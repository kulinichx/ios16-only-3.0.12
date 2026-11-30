const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const { parseOpenStep } = require('./helpers/openstep.cjs');

const root = path.resolve(__dirname, '..');
const read = relative => fs.readFileSync(path.join(root, relative), 'utf8');
const runtime = read('BaseBin/roothidehooks/src/lowpowerschedule.m');
const header = read('BaseBin/roothidehooks/src/RCLowPowerSchedule.h');
const controller = read('Application/Dopamine/UI/Settings/DOLowPowerScheduleController.m');
const environment = read('Application/Dopamine/Jailbreak/DOEnvironmentManager.m');
const settings = read('Application/Dopamine/UI/Settings/DOSettingsController.m');

function body(source, signature) {
  const start = source.indexOf(signature);
  assert.ok(start >= 0, `Missing source block: ${signature}`);
  const opening = source.indexOf('{', start + signature.length);
  let depth = 0;
  for (let index = opening; index < source.length; index++) {
    if (source[index] === '{') depth++;
    if (source[index] === '}' && --depth === 0) return source.slice(opening + 1, index);
  }
  assert.fail(`Unclosed source block: ${signature}`);
}

test('SpringBoard owns the event-driven scheduler, not the app lifecycle', () => {
  assert.match(read('BaseBin/roothidehooks/src/springboard.x'), /rcScheduleServicesStartAfterLaunch\(\)/);
  assert.match(read('BaseBin/roothidehooks/src/springboardservices.m'), /rcLowPowerScheduleStart\(\)/);
  assert.match(runtime, /rcScheduleRuntimeRoot\(\)/);
  assert.match(runtime, /NSClassFromString\(@"PCPersistentTimer"\)/);
  assert.match(runtime, /setDisableSystemWaking:NO/);
  assert.match(runtime, /setMinimumEarlyFireProportion:0\.0/);
  assert.match(runtime, /setEarlyFireConstantInterval:0\.0/);
  assert.doesNotMatch(runtime, /NSTimer|sleep\(|dispatch_source_create/);
});

test('configuration validation and local calendar handle daily and DST boundaries', () => {
  assert.match(header, /CFBooleanGetTypeID\(\)/);
  assert.match(header, /initWithUUIDString:/);
  assert.match(header, /StartMinute.*EndMinute/s);
  assert.match(header, /NSCalendarMatchNextTime \| NSCalendarMatchFirst/);
  assert.match(header, /dateByAddingUnit:NSCalendarUnitDay/);
  assert.match(header, /NSTimeZone\.localTimeZone/);
  assert.doesNotMatch(header, /86400/);
});

test('storage is bounded and atomic and writes are restricted to the unsandboxed RootHide path', () => {
  assert.match(header, /> 16384/);
  assert.match(header, /rename\(temporary\.fileSystemRepresentation, path\.fileSystemRepresentation\)/);
  assert.match(header, /NSDataWritingFileProtectionNone/);
  assert.match(header, /NSFilePosixPermissions: @0600/);
  const save = body(environment, '- (BOOL)saveLowPowerScheduleConfiguration:');
  assert.match(save, /!self\.isJailbroken/);
  assert.match(save, /rcLowPowerConfigurationValid\(configuration\)/);
  assert.match(save, /runUnsandboxed/);
  assert.match(save, /notify_post\(RC_LOW_POWER_CHANGED\)/);
  assert.doesNotMatch(save, /runAsRoot/);
});

test('scheduler checks private ABI, arms the next event before applying mode, and bounds retries', () => {
  const refresh = body(runtime, '- (void)refresh\n');
  assert.match(refresh, /rcLowPowerAPIsAvailable\(\)/);
  assert.match(refresh, /@try/);
  assert.match(refresh, /@catch/);
  const apply = body(runtime, '- (NSString *)applyEvent:');
  assert.ok(refresh.indexOf('[self armForDate:next[@"Date"]]') < refresh.indexOf('[self applyEvent:'));
  assert.ok(refresh.indexOf('rcLowPowerEventIsDeferred(configuration, previous)') < refresh.indexOf('[self applyEvent:'));
  assert.ok(apply.indexOf('configurationIsCurrent:configuration') < apply.indexOf('requestPowerMode:target'));
  assert.match(apply, /if \(self\.systemLowPowerEnabled == target\) \{\s*self\.lastHandled = event/);
  assert.match(refresh, /if \(!\[configuration\[@"Enabled"\] boolValue\]\)/);
  assert.match(refresh, /self\.retryCount < 4/);
  assert.match(refresh, /self\.retryAfter/);
  assert.match(refresh, /saved\[@"LastHandled"\]/);
});

test('the iOS 16 void setter is called by the backend and confirmed separately', () => {
  assert.match(runtime, /- \(void\)setPowerMode:\(NSInteger\)mode/);
  assert.match(body(runtime, 'static BOOL rcPowerSetterMatches'), /"vBc", "q@"/);
  assert.match(body(runtime, '- (BOOL)requestPowerMode:'), /rcSubmitPowerMode\(power, enabled \? 1 : 0\)/);
  assert.match(body(runtime, 'static BOOL rcSubmitPowerMode'), /\[invocation invokeWithTarget:power\]/);
  assert.doesNotMatch(body(runtime, 'static BOOL rcLowPowerAPIsAvailable'), /setUserVisible:/);
});

test('settings exposes the schedule while jailbroken and UI never applies system mode directly', () => {
  assert.match(settings, /DOLowPowerScheduleController\.h/);
  assert.match(settings, /PowerSchedule_Title/);
  assert.match(settings, /lowPowerSchedulePressed/);
  assert.match(settings, /pushViewController:\[DOPowerScheduleController new\]/);
  assert.match(controller, /DOScheduleTimePicker\(minute, self/);
  assert.match(read('Application/Dopamine/UI/Settings/DOScheduleTimePicker.h'), /UIDatePickerModeTime/);
  assert.match(controller, /start == end/);
  assert.doesNotMatch(controller, /RC_LOW_POWER_QUERY|notify_post|UIActivityIndicatorView|scheduledTimer/);
  assert.equal((controller.match(/dispatch_after\(/g) || []).length, 1);
  assert.doesNotMatch(body(controller, '- (void)finishScheduleWait:'), /beginScheduleWait:|writeConfiguration:/);
  assert.match(controller, /runtimeStatus\[@"Revision"\] isEqual:self\.savedConfiguration\[@"Revision"\]/);
  assert.match(controller, /notify_cancel\(self\.statusToken\)/);
  assert.doesNotMatch(controller, /setPowerMode:/);
  const refresh = body(runtime, '- (void)refresh\n');
  const disabled = refresh.match(
    /if \(!\[configuration\[@"Enabled"\] boolValue\]\) \{([\s\S]*?)\n    \}/,
  )[1];
  assert.match(disabled, /disableWithConfiguration:configuration/);
  const stop = body(runtime, '- (void)disableWithConfiguration:');
  assert.match(body(runtime, '- (BOOL)requestPowerOff'), /requestPowerMode:NO/);
  assert.match(stop, /saved\[@"DisableRequest"\] isEqual:request/);
  assert.match(stop, /!self\.systemLowPowerEnabled\) self\.disableState = @"disabled"/);
  assert.match(stop, /self\.disableAttempts >= 3\) self\.disableState = @"applyFailed"/);
});

test('the enable prompt defers both edges and status never predicts an unconfirmed stop', () => {
  const prompt = body(controller, '- (void)settingsChanged');
  assert.match(prompt, /previous\[@"PowerMode"\]/);
  assert.match(prompt, /enablePlanDeferringCurrentWindow:YES/);
  const prepare = body(controller, '- (NSString *)prepareConfiguration:');
  assert.match(prepare, /configuration\[@"SkipThrough"\] = rcLowPowerEvent/);
  const status = body(controller, '- (NSString *)statusText');
  assert.doesNotMatch(status, /rcLowPowerEvent\(/);
  assert.match(status, /!\[next\[@"PowerMode"\] boolValue\] && systemOn/);
});

test('scheduler confirms system changes, rejects stale writes and skips a deferred window', {
  skip: process.platform !== 'darwin' ? 'Requires macOS Foundation.' : false,
}, t => {
  const dir = fs.mkdtempSync(path.join(require('node:os').tmpdir(), 'schedule-disable-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const run = require('node:child_process').execFileSync;
  const bin = path.join(dir, 'test');
  run('xcrun', ['clang', '-fobjc-arc', '-fblocks', '-framework', 'Foundation', '-Wl,-export_dynamic', '-I',
    path.join(root, 'BaseBin/roothidehooks/src'), path.join(root, 'tests/fixtures/lowpower-disable-harness.m'),
    path.join(root, 'BaseBin/roothidehooks/src/scheduleruntime.m'), '-o', bin]);
  run(bin, [dir]);
});

test('injected services use cached systemhook data and defer their single startup until UIKit launch', () => {
  const startup = read('BaseBin/roothidehooks/src/springboardservices.m');
  const storage = read('BaseBin/roothidehooks/src/scheduleruntime.m');
  const battery = read('BaseBin/roothidehooks/src/batteryrecord.m');
  assert.doesNotMatch(runtime + battery + storage, /jbclient_get_jbroot|jbserver_xpc_send|dispatch_sync/);
  assert.match(storage, /dlsym\(RTLD_DEFAULT, "JB_RootPath"\)/);
  assert.match(read('.github/workflows/build.yml'), /grep -Fx '_JB_RootPath' "systemhook-\$architecture-exports\.txt"/);
  assert.match(startup, /addObserverForName:UIApplicationDidFinishLaunchingNotification/);
  assert.equal((startup.match(/rcLowPowerScheduleRefresh\(\);/g) || []).length, 1);
  assert.equal((startup.match(/rcBatteryRecordRefresh\(\);/g) || []).length, 1);
  assert.ok(startup.indexOf('rcBatteryRecordStart();') < startup.indexOf('rcLowPowerScheduleRefresh();'));
  assert.doesNotMatch(body(runtime, 'void rcLowPowerScheduleStart(void)'), /\[scheduler refresh\];\s*\}\);\s*\}\);/);
  assert.doesNotMatch(body(battery, 'void rcBatteryRecordStart(void)'), /dispatch_async/);
  assert.match(body(runtime, '- (void)publishStatus:'), /rcSchedulePublishDictionary/);
  assert.match(body(battery, '- (void)publish\n'), /rcSchedulePublishDictionary/);
  assert.match(storage, /CFPropertyListCreateDeepCopy/);
  assert.ok(storage.indexOf('rcLowPowerWriteDictionary(snapshot') < storage.indexOf('notify_post('));
});

test('production startup waits for launch and stalled status writes keep the main run loop responsive', {
  skip: process.platform !== 'darwin' ? 'Requires macOS Foundation; exercises production lifecycle and asynchronous storage.' : false,
}, t => {
  const dir = fs.mkdtempSync(path.join(require('node:os').tmpdir(), 'schedule-startup-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const run = require('node:child_process').execFileSync;
  const bin = path.join(dir, 'test');
  run('xcrun', ['clang', '-fobjc-arc', '-fblocks', '-Wall', '-Wextra', '-Werror',
    '-framework', 'Foundation', '-Wl,-export_dynamic', '-I', path.join(root, 'BaseBin/roothidehooks/src'),
    path.join(root, 'tests/fixtures/schedule-startup-harness.m'),
    path.join(root, 'BaseBin/roothidehooks/src/scheduleruntime.m'),
    path.join(root, 'BaseBin/roothidehooks/src/springboardservices.m'), '-o', bin]);
  run(bin, [dir], { timeout: 20000 });
});

test('low-power schedule uses the same full-screen navigation frame as settings', () => {
  const navigation = read('Application/Dopamine/UI/DONavigationController.m');
  const fullScreen = body(navigation, '- (BOOL)isCustomGlassFullScreenViewController:');
  assert.match(fullScreen, /DOSettingsController\.class/);
  assert.match(fullScreen, /DOLowPowerScheduleController\.class/);
  assert.match(controller, /tableView\.bounces = YES/);
  assert.match(controller, /tableView\.alwaysBounceVertical = YES/);
  assert.doesNotMatch(controller, /revealScheduleStatusIfNeeded/);
});

test('schedule footers use one custom label and cannot receive UIKit default footer text', () => {
  const battery = read('Application/Dopamine/UI/Settings/DOBatteryRecordController.m');
  assert.doesNotMatch(controller + battery, /titleForFooterInSection:/);
  const footer = body(controller, '- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:');
  assert.doesNotMatch(footer, /UITableViewHeaderFooterView/);
  assert.equal((footer.match(/\[UILabel new\]/g) || []).length, 1);
  assert.match(footer, /footerTextForSection:section/);
});

test('scheduled recording has no manual start or refresh UI and keeps an exit for active records', () => {
  const battery = read('Application/Dopamine/UI/Settings/DOBatteryRecordController.m');
  assert.doesNotMatch(controller + battery, /PowerSchedule_TapRefresh|PowerSchedule_Refreshing|BatteryRecord_Start"|requestStatus|statusWaiting|queryDate/);
  assert.match(battery, /sendBatteryRecordCommand:@"stop"/);
  assert.doesNotMatch(battery, /sendBatteryRecordCommand:@"start"/);
  const cell = body(controller, '- (void)configureStatusCell:');
  assert.match(cell, /UIAccessibilityTraitStaticText/);
  assert.match(cell, /UITableViewCellSelectionStyleNone/);
});

test('page entry prelays out the destination and uses the reported animation duration', () => {
  const transition = read('Application/Dopamine/UI/Transition/DOModalTransitionPush.m');
  assert.ok(transition.indexOf('[toViewController.view layoutIfNeeded]') < transition.indexOf('[UIView animateWithDuration:'));
  assert.match(transition, /animateWithDuration:\[self transitionDuration:transitionContext\]/);
});

test('horizontal swipes share the selected tab and give edge back priority', () => {
  const load = body(controller, '- (void)viewDidLoad');
  assert.match(load, /\[self\.contentView addGestureRecognizer:self\.pagePan\]/);
  assert.match(load, /UIScreenEdgePanGestureRecognizer\.class[\s\S]*?\[self\.pagePan requireGestureRecognizerToFail:gesture\]/);
  assert.match(load, /\[page\.tableView\.panGestureRecognizer requireGestureRecognizerToFail:self\.pagePan\]/);
  assert.match(body(controller, 'shouldReceiveTouch:(UITouch *)touch'), /UIControl\.class/);
  assert.match(body(controller, '- (void)pagePanned:'), /\[self selectPage:\[self pageIndexForHorizontalMovement:offset\.x\]\]/);
});

test('power tabs spring horizontally with the capsule and restore both pages when interrupted', () => {
  const source = controller.replace(/\r\n/g, '\n');
  const indicator = body(source, '- (void)selectIndex:(NSInteger)index animated:(BOOL)animated\n');
  const select = body(source, '- (void)selectPage:(NSInteger)index');
  const offset = body(source, '- (CGFloat)pageEntryOffsetFromIndex:');
  const finish = body(source, '- (void)finishPageTransition\n');
  assert.match(indicator, /initWithDuration:DOScheduleSwitchSpringDuration\s+dampingRatio:DOScheduleSwitchDampingRatio/);
  assert.match(body(source, '- (void)modeChanged:'), /\[self selectPage:sender\.selectedIndex\]/);
  assert.match(offset, /self\.contentView\.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft/);
  assert.match(offset, /\(nextIndex > \(NSInteger\)previousIndex\) != rightToLeft/);
  assert.match(offset, /return entersFromRight \? distance : -distance;/);
  assert.match(select, /UIAccessibilityIsReduceMotionEnabled\(\)/);
  assert.match(select, /if \(!animated\) \{ \[self finishPageTransition\]; return; \}/);
  assert.match(select, /\[self pageEntryOffsetFromIndex:previousIndex toIndex:index\]/);
  assert.match(select, /initWithDuration:DOScheduleSwitchSpringDuration\s+dampingRatio:DOSchedulePageSlideDampingRatio/);
  assert.match(select, /next\.view\.transform = CGAffineTransformMakeTranslation\(offset, 0\);/);
  assert.match(select, /previous\.view\.transform = CGAffineTransformMakeTranslation\(-offset \* 0\.5, 0\);/);
  assert.doesNotMatch(select, /maskView|CGAffineTransformMakeScale/);
  assert.match(finish, /\[animator stopAnimation:YES\]/);
  assert.match(finish, /previous\.view\.alpha = 1;\s*previous\.view\.transform = CGAffineTransformIdentity;/);
  assert.match(finish, /next\.view\.alpha = 1;\s*next\.view\.transform = CGAffineTransformIdentity;/);
  assert.match(finish, /\[self\.modeControl finishSelection\]/);
});

test('Traditional Chinese is packaged with the full string catalog and format placeholders', () => {
  const catalog = (locale) => parseOpenStep('{' + read(
    'Application/Dopamine/' + locale + '.lproj/Localizable.strings') + '\n}').value;
  const traditional = catalog('zh-Hant');
  const english = catalog('en');
  const placeholders = (text) => text.match(/%(?:\d+\$)?(?:[-+# 0]*\d*(?:\.\d+)?)?(?:ll|l|z)?[@diufsgx%]/g) || [];
  for (const [key, text] of Object.entries(english)) {
    assert.ok(traditional[key], 'Traditional Chinese is missing ' + key);
    assert.deepEqual(placeholders(traditional[key]), placeholders(text), key);
  }
  assert.equal(traditional.PowerSchedule_Title, '節能與耗電記錄');
  assert.equal(traditional.LowPowerSchedule_StartNow, '立即開啟');
  assert.equal(traditional.LowPowerSchedule_Title, '低耗電模式');
  const project = parseOpenStep(read('Application/Dopamine.xcodeproj/project.pbxproj')).value;
  assert.ok(project.objects[project.rootObject].knownRegions.includes('zh-Hant'));
  const variant = Object.values(project.objects).find(object => object.isa === 'PBXVariantGroup' && object.name === 'Localizable.strings');
  assert.ok(variant.children.some(id => project.objects[id].path === 'zh-Hant.lproj/Localizable.strings'));
  const lookup = body(read('Application/Dopamine/UI/DOUIManager.m'), '- (NSString *)localizedStringForKey:');
  assert.match(lookup, /@"zh-TW"[\s\S]*?@"zh-HK"[\s\S]*?@"zh-Hant"/);
  assert.ok(lookup.indexOf('[regionalChineseBundle localizedStringForKey:') <
    lookup.indexOf('[traditionalChineseBundle localizedStringForKey:'));
});

test('all schedule localization keys exist in the supported release locales', () => {
  const keys = new Set([...controller.matchAll(/@"(LowPowerSchedule_\w+)"/g)].map(match => match[1]));
  keys.add('LowPowerSchedule_Title');
  for (const locale of ['en', 'zh-CN', 'zh-Hans', 'zh-Hant']) {
    const strings = read(`Application/Dopamine/${locale}.lproj/Localizable.strings`);
    for (const key of keys) {
      assert.equal([...strings.matchAll(new RegExp(`^"${key}"\\s*=`, 'gm'))].length, 1,
        `${locale} must define ${key} exactly once`);
    }
  }
});

test('custom mount controls have complete English and Simplified Chinese copy', () => {
  const keys = [
    'CustomMount_Title',
    'CustomMount_Add',
    'CustomMount_Manage',
    'CustomMount_Path_Prompt',
    'CustomMount_InvalidPath',
    'CustomMount_AlreadyExists',
    'CustomMount_Failed',
    'CustomMount_SaveFailedRolledBack',
    'CustomMount_SaveFailedRollbackFailed',
    'CustomMount_Empty',
    'CustomMount_ManagePrompt',
    'CustomMount_UnmountTitle',
    'CustomMount_Unmount',
    'CustomMount_View',
    'CustomMount_Forget',
    'CustomMount_ViewUnavailable',
    'CustomMount_CleanupFailed',
    'CustomMount_SaveFailed',
    'CustomMount_UnmountedSaveFailed',
    'CustomMount_Overlap',
    'CustomMount_RemoveParentFirst',
    'CustomMount_SharedCopyPreserved',
  ];
  for (const locale of ['en', 'zh-CN', 'zh-Hans', 'zh-Hant']) {
    const strings = read(`Application/Dopamine/${locale}.lproj/Localizable.strings`);
    for (const key of keys) {
      assert.equal([...strings.matchAll(new RegExp(`^"${key}"\\s*=`, 'gm'))].length, 1,
        `${locale} must define ${key} exactly once`);
    }
  }
});

test('controller is included in the Xcode app target and SpringBoard hook source glob', () => {
  const project = read('Application/Dopamine.xcodeproj/project.pbxproj');
  assert.equal(project.match(/DOLowPowerScheduleController\.m in Sources/g)?.length, 2);
  assert.match(read('BaseBin/roothidehooks/Makefile'), /wildcard src\/\*\.m/);
});
