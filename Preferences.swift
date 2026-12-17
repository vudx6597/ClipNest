import Cocoa
let prefs=UserDefaults.standard
let testing=CommandLine.arguments.contains("--test")
var budget:Int { [4,8,16,32].contains(prefs.integer(forKey:"memory")) ? prefs.integer(forKey:"memory"):8 }
var mode:Int {
    guard let stored=prefs.object(forKey:"mode") as? Int,(0...2).contains(stored) else{return 1}
    return stored
}
func thumbnail(_ data:Data)->NSImage? {
    guard let src=CGImageSourceCreateWithData(data as CFData,nil),
          let img=CGImageSourceCreateThumbnailAtIndex(src,0,[
            kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceThumbnailMaxPixelSize:56,
            kCGImageSourceCreateThumbnailWithTransform:true
          ] as CFDictionary) else{return nil}
    return NSImage(cgImage:img,size:NSSize(width:img.width,height:img.height))
}

import ServiceManagement
let counts=[25,50,100,200]
let ages=[0,900,3600,86400]
var clipCount:Int{let n=prefs.integer(forKey:"clipCount");return counts.contains(n) ? n:100}
var expiry:Int{let n=prefs.integer(forKey:"expire");return ages.contains(n) ? n:0}

final class Preferences:NSWindow,NSWindowDelegate {
    weak var body:NSView?
    var recording:Int?
    var binds:Shortcuts{Shortcuts.shared}
    var login:SMAppService{.mainApp}
    init(){
        super.init(contentRect:NSRect(x:0,y:0,width:420,height:638),styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        isReleasedWhenClosed=false;delegate=self;center()
    }
    func windowWillClose(_ notification:Notification){finish();app.settings=nil}
    func windowDidResignKey(_ notification:Notification){if recording != nil{finish();layoutBody()}}
    func finish(){if recording != nil{recording=nil;binds.install()}}
    func show(){
        finish();layoutBody()
        NSApp.activate(ignoringOtherApps:true);makeKeyAndOrderFront(nil)
    }
    func layoutBody(){
        title="ClipNest  ·  "+tr("Cài đặt","Settings","设置","設定")
        let root=GlassBody(frame:contentView!.bounds)
        titlebarAppearsTransparent=true
        installGlass(root,radius:22);body=root
        func put(_ v:NSView,_ x:Int,_ y:Int,_ w:Int,_ h:Int=24){
            v.frame=NSRect(x:x,y:y,width:w,height:h);root.addSubview(v)
        }
        func section(_ text:String,_ y:Int,_ h:Int){
            let l=label(text,13,true);l.textColor = .secondaryLabelColor;put(l,22,y+h+2,380)
            put(Surface(),12,y,396,h)
        }
        func choice(_ name:String,_ y:Int,_ values:[String],_ i:Int,_ tag:Int){
            put(label(name,13),24,y,198)
            let b=NSPopUpButton(frame:.zero,pullsDown:false);b.addItems(withTitles:values)
            b.selectItem(at:i);b.tag=tag;b.target=self;b.action=#selector(selectOption(_:))
            put(b,223,y,174,28)
        }
        func toggle(_ name:String,_ y:Int,_ enabled:Bool,_ tag:Int){
            put(label(name,13),24,y,314)
            let s=NSSwitch();s.state=enabled ? .on:.off;s.tag=tag;s.target=self;s.action=#selector(change(_:))
            s.setAccessibilityLabel(name);put(s,356,y,40)
        }
        section(tr("Cài đặt chung","General","通用","一般"),410,160)
        let pending=login.status == .requiresApproval
        toggle(pending ? tr("Cho phép trong Mục đăng nhập","Approve in Login Items","请在登录项中允许","ログイン項目で許可"):tr("Khởi động cùng macOS","Launch at login","登录时启动","ログイン時に開く"),537,login.status == .enabled,6)
        choice(tr("Hiện khay","Show shelf","显示托盘","表示方法"),505,[tr("Khi kéo mục","On drag","拖动时","ドラッグ時"),tr("Lắc khi kéo","Shake while dragging","拖动时摇动","ドラッグ中に振る"),tr("Thủ công","Manual","手动","手動")],mode,0)
        toggle(tr("Tự ẩn khay trống","Hide empty shelves","隐藏空托盘","空のシェルフを隠す"),477,!prefs.bool(forKey:"keepEmpty"),1)
        toggle(tr("Thanh chia sẻ nhanh","Quick sharing","快速共享","クイック共有"),447,!prefs.bool(forKey:"disableShare"),7)
        choice(tr("Ngôn ngữ","Language","语言","言語"),416,languages,language,5)
        section(tr("Phím tắt","Shortcuts","快捷键","ショートカット"),267,108)
        let names=[tr("Mở / ẩn khay","Toggle shelf","显示或隐藏托盘","シェルフの表示切替"),tr("Tạo khay từ clipboard","Shelf from clipboard","从剪贴板创建","クリップボードから作成"),tr("Lịch sử clipboard","Clipboard history","剪贴板历史","履歴")]
        for (row,i) in [0,2,1].enumerated(){
            let y=342-row*32
            put(label(names[i],13),24,y,218)
            let text=recording==i ? tr("Nhấn tổ hợp…","Press keys…","按快捷键…","キーを入力…"):binds.list[i].title
            let b=NSButton(title:text,target:self,action:#selector(record(_:)))
            b.tag=i;b.bezelStyle = .rounded;b.setAccessibilityLabel(names[i])
            if recording==i{b.bezelColor = .controlAccentColor}
            if recording==nil && !binds.active.contains(i){b.title="⚠ "+text;b.contentTintColor = .systemOrange;b.toolTip=conflict}
            put(b,243,y-1,154,28)
        }
        section(tr("Clipboard","Clipboard","剪贴板","クリップボード"),47,182)
        toggle(tr("Ghi lịch sử","Record history","记录历史","履歴を記録"),195,!app.paused,2)
        toggle(tr("Lưu ảnh","Include images","记录图片","画像を記録"),164,!prefs.bool(forKey:"skipImages"),3)
        choice(tr("Số mục tối đa","Maximum items","最大项目数","最大件数"),129,counts.map(String.init),counts.firstIndex(of:clipCount)!,4)
        choice(tr("Tự xóa sau","Clear after","自动删除","自動消去"),96,[tr("Khi thoát","On quit","退出时","終了時"),tr("15 phút","15 minutes","15 分钟","15分"),tr("1 giờ","1 hour","1 小时","1時間"),tr("1 ngày","1 day","1 天","1日")],ages.firstIndex(of:expiry)!,8)
        let clear=NSButton(title:tr("Xóa lịch sử…","Clear history…","清空历史…","履歴を消去…"),target:self,action:#selector(clearClips))
        clear.contentTintColor = .systemRed;put(clear,21,57,146,28)
        let version=label("ClipNest "+(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""),11)
        version.textColor = .secondaryLabelColor;put(version,22,9,120)
        put(NSButton(title:tr("Khôi phục mặc định","Restore defaults","恢复默认","初期設定に戻す"),target:self,action:#selector(reset)),209,8,192,28)
    }
    var conflict:String{tr("Phím tắt không hợp lệ hoặc đã được dùng.","Invalid or unavailable shortcut.","快捷键无效或已被占用。","無効または使用中のキーです。")}
    @objc func record(_ b:NSButton){
        if recording==b.tag{finish()}else{recording=b.tag;binds.pause()}
        layoutBody()
    }
    override func sendEvent(_ event:NSEvent){
        if let i=recording{
            if event.type == .leftMouseDown{finish();layoutBody();return}
            if event.type == .keyDown{
                if event.keyCode==53{finish();layoutBody();return}
                recording=nil
                let binding=Binding.from(event)
                let ok=binding.map{binds.assign($0,at:i)} ?? false
                if binding==nil{binds.install()}
                layoutBody()
                if !ok{let a=NSAlert();a.messageText=conflict;a.runModal()}
                return
            }
        }
        super.sendEvent(event)
    }
    @objc func clearClips(){app.clearHistory()}
    @objc func reset(){
        let alert=NSAlert();alert.messageText=tr("Khôi phục cài đặt mặc định?","Restore defaults?","恢复默认设置？","初期設定に戻しますか？")
        alert.addButton(withTitle:"OK");alert.addButton(withTitle:tr("Hủy","Cancel","取消","キャンセル"))
        guard alert.runModal() == .alertFirstButtonReturn else{return}
        for key in ["mode","lang","skipImages","keepEmpty","disableShare","memory","clipCount","expire","bindings"]{prefs.removeObject(forKey:key)}
        language=systemLanguage();prefs.set(language,forKey:"lang");binds.list=Binding.defaults;binds.install()
        app.setPaused(false);app.setupDrag();historyLimit(budget);app.applyHistoryLimits()
        app.historyWindow?.close();app.panels.forEach{$0.render()}
        setLogin(true);show()
    }
    func setLogin(_ enabled:Bool){
        if testing{return}
        do{
            if enabled{
                if login.status == .requiresApproval{SMAppService.openSystemSettingsLoginItems()}
                else if login.status != .enabled{try login.register()}
            }else{try login.unregister()}
        }catch{NSApp.presentError(error)}
    }
    @objc func change(_ s:NSSwitch){
        let off=s.state == .off
        switch s.tag{
        case 1:prefs.set(off,forKey:"keepEmpty")
        case 2:app.setPaused(off)
        case 3:prefs.set(off,forKey:"skipImages")
        case 6:setLogin(!off);layoutBody()
        default:prefs.set(off,forKey:"disableShare");if off{app.panels.forEach{$0.hideActions()}}
        }
    }
    @objc func selectOption(_ b:NSPopUpButton){
        let i=b.indexOfSelectedItem
        switch b.tag{
        case 0:prefs.set(i,forKey:"mode");app.setupDrag()
        case 4:prefs.set(counts[i],forKey:"clipCount");app.applyHistoryLimits()
        case 8:prefs.set(ages[i],forKey:"expire");app.applyHistoryLimits()
        default:language=i;prefs.set(i,forKey:"lang");app.panels.forEach{$0.render()};app.historyWindow?.close();show()
        }
    }
}
