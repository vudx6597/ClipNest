import ServiceManagement
import QuickLookThumbnailing
import Cocoa
import UniformTypeIdentifiers

let fm = FileManager.default
let home = fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("ClipNest")
let state = home.appendingPathComponent("shelves.json")
let languages=["Tiếng Việt","English","简体中文","日本語","한국어","Español","Français","Deutsch"]
func systemLanguage()->Int{
    let codes=["vi","en","zh","ja","ko","es","fr","de"]
    for name in Locale.preferredLanguages{
        if let index=codes.firstIndex(of:String(name.prefix(2))){return index}
    }
    return 1
}
var language:Int={
    if let stored=prefs.object(forKey:"lang") as? Int,languages.indices.contains(stored){return stored}
    return prefs.bool(forKey:"shake2DefaultApplied") ? 0:systemLanguage()
}()
func tr(_ vi:String,_ en:String,_ zh:String,_ ja:String)->String {
    if language<4{return [vi,en,zh,ja][language]}
    return translations[en]?[language-4] ?? en
}
let legacyFiles=NSPasteboard.PasteboardType("NSFilenamesPboardType")
let imageFormats:[NSPasteboard.PasteboardType]=[.png,.tiff,.init("public.jpeg"),.init("public.heic"),.init("org.webmproject.webp")]
let types:[NSPasteboard.PasteboardType] = [.fileURL,.URL,.string,legacyFiles]+imageFormats+NSFilePromiseReceiver.readableDraggedTypes.map{NSPasteboard.PasteboardType($0)}
let colors:[NSColor] = [.systemIndigo,.systemTeal,.systemOrange,.systemPink]
struct Item:Codable,Equatable {
    let value:String
    var url:URL? { value.hasPrefix("/") && kind==0 ? URL(fileURLWithPath:value) : nil }
    let kind:Int
    var name:String { url?.lastPathComponent ?? value.components(separatedBy:.newlines).first ?? value }
    var writer:NSPasteboardWriting {
        if let u=url {return u as NSURL}
        if kind==1,let u=URL(string:value){return u as NSURL}
        return value as NSString
    }
    var icon:NSImage {
        if let u=url{return NSWorkspace.shared.icon(forFile:u.path)}
        return NSImage(systemSymbolName:kind==1 ? "globe":"doc.text",accessibilityDescription:nil)!
    }
    static func read(_ p:NSPasteboard,images:Bool=true)->[Item] {
        let paths=(p.propertyList(forType:legacyFiles) as? [String] ?? []).filter{$0.hasPrefix("/")}
        if !paths.isEmpty && !(p.types ?? []).contains(.fileURL){return paths.map{Item(value:$0,kind:0)}}
        return (p.pasteboardItems ?? []).compactMap { i in
            if let s=i.string(forType:.fileURL),let u=URL(string:s),u.isFileURL{return Item(value:u.path,kind:0)}
            let link=i.string(forType:.URL)
            if let s=link,let u=URL(string:s),u.isFileURL{return Item(value:u.path,kind:0)}
            if images,let type=i.availableType(from:imageFormats),let d=i.data(forType:type),let png=NSBitmapImageRep(data:d)?.representation(using:.png,properties:[:]){
                let folder=home.appendingPathComponent("Images")
                let u=folder.appendingPathComponent(UUID().uuidString+".png")
                do {try fm.createDirectory(at:folder,withIntermediateDirectories:true);try png.write(to:u,options:.atomic);return Item(value:u.path,kind:0)} catch {NSApp.presentError(error)}
            }
            if let s=link,URL(string:s)?.scheme != nil{return Item(value:s,kind:1)}
            if let s=i.string(forType:.string),!s.isEmpty{return Item(value:s,kind:2)}
            return nil
        }
    }
    func export(to dir:URL)throws->URL {
        let base=url?.lastPathComponent ?? (kind==1 ? "Link.webloc":"Text.txt")
        var dest=dir.appendingPathComponent(base)
        var n=1
        while fm.fileExists(atPath:dest.path){
            n+=1
            let ext=(base as NSString).pathExtension
            dest=dir.appendingPathComponent((base as NSString).deletingPathExtension+" (\(n))"+(ext.isEmpty ? "":"."+ext))
        }
        if let u=url {try fm.copyItem(at:u,to:dest)}
        else if kind==1 {try PropertyListEncoder().encode(["URL":value]).write(to:dest,options:.withoutOverwriting)}
        else {try Data(value.utf8).write(to:dest,options:.withoutOverwriting)}
        return dest
    }
}
struct Shelf:Codable {
    var title=tr("Khay mới","New shelf","新托盘","新規シェルフ")
    var items=[Item]()
    var pinned=false
    var color=0
}
func label(_ s:String,_ size:CGFloat,_ bold:Bool=false)->NSTextField {
    let l=NSTextField(labelWithString:s)
    l.font = .systemFont(ofSize:size,weight:bold ? .semibold:.regular)
    l.lineBreakMode = .byTruncatingMiddle
    return l
}
func symbol(_ s:String)->NSImage {NSImage(systemSymbolName:s,accessibilityDescription:nil)!}
class Menu:NSMenu {
    func action(_ title:String,_ block:@escaping ()->Void){
        let a=NSMenuItem(title:title,action:#selector(run(_:)),keyEquivalent:"")
        a.target=self;a.representedObject=block;addItem(a)
    }
    @objc func run(_ a:NSMenuItem){(a.representedObject as? ()->Void)?()}
}
class Target:NSView {
    var drop:((NSPasteboard)->Bool)?
    var highlight=false {didSet{if oldValue != highlight{needsDisplay=true}}}
    override init(frame:NSRect){super.init(frame:frame);registerForDraggedTypes(types)}
    required init?(coder:NSCoder){fatalError()}
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        if let row=sender.draggingSource as? Row,row.window===window{return []}
        let mask=sender.draggingSourceOperationMask
        let op:NSDragOperation=mask.contains(.copy) ? .copy:(mask.contains(.link) ? .link:(mask.contains(.generic) ? .generic:[]))
        highlight = !op.isEmpty
        return op
    }
    override func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation{draggingEntered(sender)}
    override func prepareForDragOperation(_ sender:NSDraggingInfo)->Bool{!draggingEntered(sender).isEmpty}
    override func draggingExited(_ sender:NSDraggingInfo?){highlight=false}
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {highlight=false;return drop?(sender.draggingPasteboard) ?? false}
    override func concludeDragOperation(_ sender:NSDraggingInfo?){highlight=false}
    override func draw(_ r:NSRect){
        if highlight {NSColor.controlAccentColor.withAlphaComponent(0.25).setFill();NSBezierPath(roundedRect:bounds,xRadius:12,yRadius:12).fill()}
    }
}
class Tray:Target {
    var accent=colors[0]
    var empty=true
    override func draw(_ r:NSRect){
        drawGlassRim(bounds,radius:22)
        if bounds.width==196{
            NSColor.labelColor.withAlphaComponent(0.18).setFill()
            NSBezierPath(roundedRect:NSRect(x:80,y:187,width:36,height:3.5),xRadius:2,yRadius:2).fill()
        }
        if highlight{
            let shape=NSBezierPath(roundedRect:bounds.insetBy(dx:2,dy:2),xRadius:21,yRadius:21)
            accent.withAlphaComponent(0.14).setFill();shape.fill()
            accent.setStroke();shape.lineWidth=3;shape.stroke()
        }
        if empty{
            let halo=NSBezierPath(ovalIn:NSRect(x:72,y:75,width:52,height:52))
            accent.withAlphaComponent(highlight ? 0.22:0.10).setFill();halo.fill()
        }
    }
    override func mouseDown(with e:NSEvent){window?.performDrag(with:e)}
}
class ShelfList:NSView {
    override var isFlipped:Bool{true}
    weak var panel:Panel?
    var visible=[Int:Row]()
    func attach(_ scroll:NSScrollView){
        scroll.documentView=self
        scroll.contentView.postsBoundsChangedNotifications=true
        NotificationCenter.default.addObserver(self,selector:#selector(updateRows),name:NSView.boundsDidChangeNotification,object:scroll.contentView)
        updateRows()
    }
    @objc func updateRows(){
        guard let p=panel else{return}
        let count=p.model.items.count
        let step:CGFloat=p.listMode ? 46:112
        let cols=p.listMode ? 1:3
        let start=max(0,Int(visibleRect.minY/step)*cols)
        let end=min(count,Int(ceil(visibleRect.maxY/step))*cols)
        let range=start..<max(start,end)
        for n in Array(visible.keys) where !range.contains(n){visible.removeValue(forKey:n)?.removeFromSuperview()}
        for n in range where visible[n]==nil{
            let item=p.model.items[n]
            let row=Row();row.panel=p;row.items=[item];row.toolTip=item.value
            visible[n]=row
            let w:CGFloat=p.listMode ? 336:110
            let h=step-4
            p.put(row,CGFloat(n%cols)*114,CGFloat(n/cols)*step,w,h,self)
            let caption=label(item.name,12,true)
            caption.alignment=p.listMode ? .left:.center
            p.put(caption,p.listMode ? 48:5,p.listMode ? 21:20,p.listMode ? 213:w-10,17,row)
            let info=label(ByteCountFormatter.string(fromByteCount:p.sizeOf(item),countStyle:.file),10)
            info.textColor = .secondaryLabelColor;info.alignment=caption.alignment
            p.put(info,p.listMode ? 48:5,p.listMode ? 4:4,p.listMode ? 206:w-10,15,row)
            let icon=NSImageView(image:item.icon);icon.imageScaling = .scaleProportionallyUpOrDown
            if p.listMode{p.put(icon,6,5,32,32,row)}else{p.put(icon,9,41,w-18,60,row)}
            if let url=item.url{row.loadPreview(url,icon)}
            else if item.kind==2 && !p.listMode{
                icon.isHidden=true
                let text=NSTextField(wrappingLabelWithString:String(item.value.prefix(120)))
                text.font = .systemFont(ofSize:11);text.maximumNumberOfLines=3
                p.put(text,10,43,90,50,row)
            }
            let bar=NSVisualEffectView()
            bar.material = .popover;bar.blendingMode = .withinWindow;bar.state = .active
            bar.wantsLayer=true;bar.layer?.cornerRadius=7;bar.layer?.masksToBounds=true
            row.controls=bar
            p.put(bar,p.listMode ? 268:24,p.listMode ? 8:2,62,26,row)
            p.button("eye",tr("Xem nhanh","Preview","预览","プレビュー"),3,0,#selector(Panel.viewItem(_:)),bar,n)
            p.button("minus.circle",tr("Bỏ khỏi khay","Remove from shelf","移出托盘","取り除く"),33,0,#selector(Panel.removeItem(_:)),bar,n)
            row.hover(false)
            row.addTrackingArea(NSTrackingArea(rect:row.bounds,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:row,userInfo:nil))
        }
    }
}
class Row:NSView,NSDraggingSource {
    weak var caption:NSTextField?
    weak var controls:NSView?
    private var requests=[QLThumbnailGenerator.Request]()
    private static let images:OperationQueue={
        let q=OperationQueue();q.qualityOfService = .userInitiated;q.maxConcurrentOperationCount=2;return q
    }()
    private var jobs=[Operation]()
    deinit{jobs.forEach{$0.cancel()};for request in requests{QLThumbnailGenerator.shared.cancel(request)}}
    func loadPreview(_ url:URL,_ icon:NSImageView){
        if UTType(filenameExtension:url.pathExtension)?.conforms(to:.image)==true {
            let limit=Int(max(icon.bounds.width,icon.bounds.height)*(window?.backingScaleFactor ?? 2))
            let job=BlockOperation{[weak self,weak icon] in
                guard self != nil,let source=CGImageSourceCreateWithURL(url as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary),
                      let thumb=CGImageSourceCreateThumbnailAtIndex(source,0,[
                        kCGImageSourceCreateThumbnailFromImageAlways:true,
                        kCGImageSourceCreateThumbnailWithTransform:true,
                        kCGImageSourceThumbnailMaxPixelSize:limit
                      ] as CFDictionary) else{return}
                DispatchQueue.main.async{[weak icon] in
                    icon?.image=NSImage(cgImage:thumb,size:.zero)
                }
            }
            jobs.append(job);Row.images.addOperation(job)
            return
        }
        let req=QLThumbnailGenerator.Request(fileAt:url,size:icon.bounds.size,scale:window?.backingScaleFactor ?? 2,representationTypes:.thumbnail)
        requests.append(req)
        QLThumbnailGenerator.shared.generateBestRepresentation(for:req){ [weak self,weak icon] result,_ in
            DispatchQueue.main.async{
                self?.requests.removeAll{$0===req}
                if let result{icon?.image=result.nsImage}
            }
        }
    }
    var stack=false
    var bulk=false
    var over=false
    func hover(_ on:Bool){
        over=on
        controls?.isHidden = !on
        caption?.isHidden = on || items.first?.kind==2
        needsDisplay=true
    }
    override func mouseEntered(with event:NSEvent){hover(true)}
    override func mouseExited(with event:NSEvent){hover(false)}
    override func hitTest(_ point:NSPoint)->NSView?{
        guard let view=super.hitTest(point) else{return nil}
        return view is NSButton ? view:self
    }
    override func draw(_ r:NSRect){
        guard let panel,!stack else{return}
        if let i=items.first,panel.selected.contains(i.value){
            let selected=NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:14,yRadius:14)
            NSColor.controlAccentColor.withAlphaComponent(0.21).setFill();selected.fill()
            NSColor.controlAccentColor.setStroke();selected.lineWidth=1.6;selected.stroke()
            return
        }
        let tint=bulk ? panel.tray.accent:NSColor.labelColor
        tint.withAlphaComponent(bulk ? 0.15:(over ? 0.10:0.023)).setFill()
        NSBezierPath(roundedRect:bounds.insetBy(dx:0,dy:bulk ? 0:1),xRadius:14,yRadius:14).fill()
    }
    weak var panel:Panel?
    var items=[Item]()
    var origin=NSPoint.zero
    override func mouseDown(with e:NSEvent){
        origin=e.locationInWindow
        if !bulk,e.clickCount==2,let item=items.last {panel?.preview(item)}
    }
    override func mouseUp(with e:NSEvent){
        guard !stack,e.clickCount==1,let p=panel,let item=items.first,bounds.contains(convert(e.locationInWindow,from:nil)) else{return}
        if !p.selected.insert(item.value).inserted{p.selected.remove(item.value)}
        p.updateSelection()
    }
    var sharing=false
    var dragged=[Item]()
    override func mouseDragged(with e:NSEvent){
        guard hypot(origin.x-e.locationInWindow.x,origin.y-e.locationInWindow.y)>3 else{return}
        let p=convert(e.locationInWindow,from:nil)
        dragged=items
        if !stack,let p=panel,let i=items.first,p.selected.contains(i.value){dragged=p.chosen}
        let list=dragged.enumerated().map { index,item -> NSDraggingItem in
            let d=NSDraggingItem(pasteboardWriter:item.writer)
            d.setDraggingFrame(NSRect(x:p.x-16+CGFloat(min(index,4))*3,y:p.y-16,width:32,height:32),contents:item.icon)
            return d
        }
        sharing=false
        panel?.showActions()
        beginDraggingSession(with:list,event:e,source:self)
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation{.copy}
    func draggingSession(_ session:NSDraggingSession,endedAt point:NSPoint,operation:NSDragOperation){
        if testing {print("operation",operation.rawValue,sharing)}
        panel?.hideActions()
        if !sharing,!operation.isEmpty,let panel,!panel.model.pinned{
            panel.model.items.removeAll{dragged.contains($0)}
            if panel.model.items.isEmpty {panel.dismiss()}else{panel.render()}
        }
    }
}
class Panel:NSPanel,NSWindowDelegate {
    override var canBecomeKey:Bool{true}
    @objc func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation{tray.draggingEntered(sender)}
    @objc func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation{tray.draggingUpdated(sender)}
    @objc func draggingExited(_ sender:NSDraggingInfo?){tray.draggingExited(sender)}
    @objc func prepareForDragOperation(_ sender:NSDraggingInfo)->Bool{tray.prepareForDragOperation(sender)}
    @objc func performDragOperation(_ sender:NSDraggingInfo)->Bool{tray.performDragOperation(sender)}
    @objc func concludeDragOperation(_ sender:NSDraggingInfo?){tray.concludeDragOperation(sender)}

    var shareStrip:ShareStrip?
    var model:Shelf
    let tray=Tray(frame:.zero)
    init(_ s:Shelf){
        model=s
        super.init(contentRect:NSRect(x:0,y:0,width:196,height:196),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed=false;isOpaque=false;backgroundColor = .clear;hasShadow=true
        level = .floating;hidesOnDeactivate=false;collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        installGlass(tray,radius:23);delegate=self;registerForDraggedTypes(types)
        tray.drop={ [weak self] p in self?.add(p) ?? false }
        render()
    }
    func show(at point:NSPoint){
        let screen=NSScreen.screens.first{$0.frame.contains(point)} ?? NSScreen.main!
        let area=screen.visibleFrame.insetBy(dx:8,dy:8)
        setFrameOrigin(NSPoint(x:min(max(point.x-frame.width/2,area.minX),area.maxX-frame.width),y:min(max(point.y-frame.height+42,area.minY),area.maxY-frame.height)))
        orderFrontRegardless()
    }
    var receiving=0
    @discardableResult func add(_ p:NSPasteboard)->Bool {
        if !(p.types ?? []).contains(.fileURL),
           let promises=p.readObjects(forClasses:[NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],!promises.isEmpty{
            for promise in promises{
                let dir=home.appendingPathComponent("Imports/"+UUID().uuidString)
                do{try fm.createDirectory(at:dir,withIntermediateDirectories:true)}catch{NSApp.presentError(error);continue}
                receiving+=1
                promise.receivePromisedFiles(atDestination:dir,options:[:],operationQueue:.main){[weak self] url,error in
                    guard let self else{return}
                    self.receiving=max(0,self.receiving-1)
                    if let error{NSApp.presentError(error);return}
                    self.model.items.append(Item(value:url.path,kind:0));self.render()
                }
            }
            return true
        }
        let input=Item.read(p)
        guard !input.isEmpty else{return false}
        for i in input where !model.items.contains(i){model.items.append(i)}
        render();return true
    }
    func put(_ v:NSView,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ parent:NSView?=nil){
        v.frame=NSRect(x:x,y:y,width:w,height:h);(parent ?? tray).addSubview(v)
    }
    func button(_ name:String,_ tip:String,_ x:CGFloat,_ y:CGFloat,_ sel:Selector,_ parent:NSView?=nil,_ tag:Int=0){
        let b=NSButton(image:symbol(name),target:self,action:sel)
        b.isBordered=false;b.toolTip=tip;b.tag=tag;b.contentTintColor=name=="pin.fill" ? colors[model.color]:.secondaryLabelColor
        put(b,x,y,26,26,parent)
    }
    var listMode=false
    var selected=Set<String>()
    weak var summary:NSTextField?
    weak var grid:ShelfList?
    var chosen:[Item]{model.items.filter{selected.contains($0.value)}}
    func sizeOf(_ item:Item)->Int64{
        if let u=item.url{return Int64((try? u.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)}
        return Int64(item.value.utf8.count)
    }
    func updateSelection(){
        let chosen=chosen
        let total=chosen.reduce(Int64(0)){$0+sizeOf($1)}
        let prefix=tr("Đã chọn","Selected","已选择","選択済み")
        summary?.stringValue=chosen.isEmpty ? tr("Chọn mục để kéo","Select items to drag","选择要拖动的项","項目を選択"):prefix+" "+String(chosen.count)+" · "+ByteCountFormatter.string(fromByteCount:total,countStyle:.file)
        grid?.visible.values.forEach{$0.needsDisplay=true}
    }
    @objc func finder(){
        let urls=(selected.isEmpty ? model.items:chosen).compactMap{$0.url}
        if !urls.isEmpty{NSWorkspace.shared.activateFileViewerSelecting(urls)}
    }
    @objc func changeLayout(){listMode.toggle();render()}
    @objc func sortItems(){
        let m=Menu()
        m.action(tr("Tên","Name","名称","名前")){self.model.items.sort{$0.name.localizedStandardCompare($1.name) == .orderedAscending};self.render()}
        m.action(tr("Dung lượng","Size","大小","サイズ")){
            let ordered=self.model.items.map{($0,self.sizeOf($0))}.sorted{$0.1>$1.1}
            self.model.items=ordered.map{$0.0};self.render()
        }
        m.action(tr("Đảo thứ tự","Reverse","反转","逆順")){self.model.items.reverse();self.render()}
        m.popUp(positioning:nil,at:NSPoint(x:240,y:230),in:tray)
    }
    func expandedView(){
        let count=model.items.count
        let group=Surface()
        put(group,205,240,121,32)
        button("chevron.left",tr("Thu gọn","Collapse","收起","閉じる"),10,243,#selector(toggleGrid))
        let title=String(count)+" "+tr("mục","items","项","項目")
        put(label(title,13,true),42,256,154,18)
        let l=label("",11);l.textColor = .secondaryLabelColor;summary=l;put(l,42,238,165,17)
        button("slider.horizontal.3",tr("Thao tác","Actions","操作","操作"),208,243,#selector(options))
        button("arrow.up.arrow.down",tr("Sắp xếp","Sort","排序","並べ替え"),238,243,#selector(sortItems))
        button(listMode ? "square.grid.2x2":"list.bullet",tr("Kiểu xem","Layout","布局","表示"),268,243,#selector(changeLayout))
        button("folder",tr("Hiện trong Finder","Reveal in Finder","在 Finder 中显示","Finder で表示"),298,243,#selector(finder))
        button("xmark",tr("Đóng","Close","关闭","閉じる"),328,243,#selector(dismiss))
        let scroll=NSScrollView();scroll.hasVerticalScroller=true;scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers=true;scroll.drawsBackground=false
        put(scroll,9,8,342,224)
        let height=listMode ? count*46:((count+2)/3)*112
        let doc=ShelfList(frame:NSRect(x:0,y:0,width:342,height:max(224,CGFloat(height))))
        grid=doc;doc.panel=self;doc.attach(scroll);updateSelection()
    }
    var expanded=false
    @objc func toggleGrid(){expanded.toggle();render()}
    func roundButton(_ name:String,_ x:CGFloat,_ action:Selector,_ hint:String){
        let b=OrbButton(image:symbol(name),target:self,action:action)
        b.toolTip=hint;b.isBordered=false;b.contentTintColor = .labelColor
        put(b,x,158,30,30)
    }
    func stack(){
        let items=model.items
        let row=Row();row.panel=self;row.items=items;row.stack=true
        row.toolTip=items.last?.name
        put(row,20,40,156,116)
        for (n,item) in items.suffix(3).reversed().enumerated().reversed(){
            let card=NSImageView(image:item.icon)
            card.imageScaling = .scaleProportionallyUpOrDown
            put(card,29+CGFloat(n)*3,9,98,98,row)
            if n>0{card.frameCenterRotation=n==1 ? -6:6}
            if let url=item.url{row.loadPreview(url,card)}
            else{
                let page=NSView()
                page.wantsLayer=true;page.layer?.cornerRadius=5;page.layer?.backgroundColor=NSColor(white:0.96,alpha:1).cgColor
                put(page,39+CGFloat(n)*3,9,78,98,row)
                if n>0{page.frameCenterRotation=n==1 ? -6:6}
                let note=NSTextField(wrappingLabelWithString:String(item.value.prefix(120)))
                note.font = .systemFont(ofSize:10);note.textColor = .darkGray
                put(note,7,7,64,80,page)
                card.isHidden=true
            }
        }
        let count=items.count
        let files=items.allSatisfy{$0.url != nil}
        let title=String(count)+" "+(files ? tr("tệp",count==1 ? "File":"Files","个文件","ファイル"):tr("mục",count==1 ? "Item":"Items","项","項目"))
        let b=OrbButton(title:title+"  ›",target:self,action:#selector(toggleGrid))
        b.font = .systemFont(ofSize:12,weight:.semibold);b.isBordered=false
        b.attributedTitle=NSAttributedString(string:b.title,attributes:[.foregroundColor:NSColor.labelColor,.font:b.font!])
        let w=max(78,min(168,b.intrinsicContentSize.width+24))
        put(b,(196-w)/2,9,w,26)
    }
    func render(){
        tray.subviews.forEach{$0.removeFromSuperview()}
        let count=model.items.count
        tray.empty=count==0;tray.accent=colors[model.color];tray.needsDisplay=true
        let custom = !(["Khay mới","New shelf","新托盘","新規シェルフ"]+(translations["New shelf"] ?? [])).contains(model.title)
        if count==0{expanded=false}
        let size=expanded ? NSSize(width:360,height:280):NSSize(width:196,height:196)
        if frame.size != size{
            let area=(screen ?? NSScreen.main)!.visibleFrame
            let x=min(max(frame.midX-size.width/2,area.minX),area.maxX-size.width)
            let y=min(max(frame.midY-size.height/2,area.minY),area.maxY-size.height)
            setFrame(NSRect(origin:NSPoint(x:x,y:y),size:size),display:true)
        }
        contentView?.layoutSubtreeIfNeeded()
        tray.frame=NSRect(origin:.zero,size:size)
        selected.formIntersection(model.items.map{$0.value})
        if !expanded{
            roundButton("xmark",8,#selector(dismiss),tr("Đóng","Close","关闭","閉じる"))
            roundButton("chevron.down",158,#selector(options),tr("Thao tác","Actions","操作","操作"))
        }
        if !expanded && (custom || model.pinned){
            let l=label((model.pinned ? "◆  ":"")+(custom ? model.title:""),11,true)
            l.alignment = .center;l.textColor=tray.accent
            put(l,42,162,112,18)
        }
        if count==0{
            let icon=NSImageView(image:symbol("tray.and.arrow.down"));icon.contentTintColor = .labelColor
            icon.imageScaling = .scaleProportionallyUpOrDown
            put(icon,85,88,26,26)
            let l=label(tr("Thả vào đây","Drop here","拖到这里","ここにドロップ"),12,true)
            l.alignment = .center;l.textColor = .labelColor;put(l,10,45,176,18)
        }else if !expanded{stack()}else{expandedView()}
        func routeToTray(_ v:NSView){
            v.unregisterDraggedTypes()
            v.subviews.forEach(routeToTray)
        }
        tray.subviews.forEach(routeToTray)
        invalidateShadow()
        if model.pinned && app.panels.contains(where:{$0===self}) {app.save()}
    }
    @objc func pasteItems(){add(.general)}
    @objc func pin(){model.pinned.toggle();render();app.save()}
    @objc func dismiss(){
        hideActions()
        orderOut(nil)
        app.panels.removeAll{$0===self}
        if model.pinned {
            app.hiddenShelves.append(model)
        }else{
            if !model.items.isEmpty {app.recent.insert(model,at:0);app.recent=Array(app.recent.prefix(6))}
        }
    }
    @objc func removeItem(_ b:NSButton){model.items.remove(at:b.tag);if model.items.isEmpty && !model.pinned && !prefs.bool(forKey:"keepEmpty"){dismiss()}else{render()}}
    @objc func viewItem(_ b:NSButton){preview(model.items[b.tag])}
    func preview(_ i:Item){
        if let url=i.url {
            let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/qlmanage");p.arguments=["-p",url.path]
            do {try p.run()}catch{NSApp.presentError(error)}
        }else{
            let a=NSAlert();a.messageText=tr("Nội dung","Content","内容","内容");a.informativeText=String(i.value.prefix(600));a.runModal()
        }
    }
    @objc func options(){
        let m=Menu()
        m.action(model.pinned ? tr("Bỏ ghim","Unpin","取消固定","固定解除"):tr("Ghim","Pin","固定","固定")){self.pin()}
        m.action(tr("Dán vào khay","Paste into shelf","粘贴到托盘","貼り付け")){self.pasteItems()}
        m.action(tr("Lịch sử clipboard","Clipboard history","剪贴板历史","履歴")+Shortcuts.shared.hint(2)){app.history.show()}
        if !model.items.isEmpty{
            let menu=Menu()
            for action in ShareAction.allCases{
                menu.action(action.title){action.open(self.selected.isEmpty || !self.expanded ? self.model.items:self.chosen)}
            }
            let entry=NSMenuItem(title:tr("Chia sẻ","Share","共享","共有"),action:nil,keyEquivalent:"")
            entry.submenu=menu;m.addItem(entry)
            m.action(tr("Nén thành ZIP…","Compress to ZIP…","压缩为 ZIP…","ZIP に圧縮…")){self.compressShelf()}
            m.items.last?.image=NSImage(systemSymbolName:"doc.zipper",accessibilityDescription:nil)
            m.action(tr("Sao chép tất cả","Copy all","复制全部","すべてコピー")){copyItems(self.model.items)}
            m.action(tr("Chép vào thư mục…","Copy to folder…","复制到文件夹…","フォルダにコピー…")){
                let d=NSOpenPanel();d.canChooseDirectories=true;d.canChooseFiles=false
                if d.runModal() == .OK,let dir=d.url{
                    let items=self.model.items
                    DispatchQueue.global(qos:.userInitiated).async{
                        do{for i in items{_=try i.export(to:dir)}}catch{DispatchQueue.main.async{NSApp.presentError(error)}}
                    }
                }
            }
            m.action(tr("Sắp xếp theo tên","Sort by name","按名称排序","名前順")){self.model.items.sort{$0.name.localizedStandardCompare($1.name) == .orderedAscending};self.render()}
        }
        m.action(tr("Đổi tên…","Rename…","重命名…","名前を変更…")){
            let a=NSAlert();a.messageText=tr("Tên khay","Shelf name","托盘名称","名前")
            let f=NSTextField(frame:NSRect(x:0,y:0,width:240,height:24));f.stringValue=self.model.title
            a.accessoryView=f;a.addButton(withTitle:"OK");a.addButton(withTitle:tr("Huỷ","Cancel","取消","キャンセル"))
            a.window.initialFirstResponder=f
            if a.runModal() == .alertFirstButtonReturn,!f.stringValue.isEmpty{self.model.title=f.stringValue;self.render()}
        }
        m.action(tr("Đổi màu","Change color","换颜色","色を変更")){self.model.color=(self.model.color+1)%colors.count;self.render()}
        m.popUp(positioning:nil,at:NSPoint(x:136,y:frame.height-36),in:tray)
    }
}
func copyItems(_ items:[Item]){
    let p=NSPasteboard.general
    p.clearContents()
    if items.allSatisfy({$0.kind != 0}) {p.setString(items.map{$0.value}.joined(separator:"\n"),forType:.string)}
    else {p.writeObjects(items.map{$0.writer})}
}
final class Clip:NSObject{
    let items:[Item]
    let png:Data?
    init(items:[Item],png:Data?){self.items=items;self.png=png}
    override func isEqual(_ object:Any?)->Bool{
        guard let other=object as? Clip else{return false}
        return items==other.items && png==other.png
    }
    override var hash:Int{items.count ^ (png?.count ?? items.first?.value.hashValue ?? 0)}
    var title:String {png != nil ? tr("Hình ảnh","Image","图片","画像"):items.map{$0.name}.joined(separator:", ")}
    func copyToClipboard(){
        if let png {let p=NSPasteboard.general;p.clearContents();p.setData(png,forType:.png)}
        else{copyItems(items)}
    }
    func store(){
        let size=items.reduce(64){$0+32+$1.value.utf8.count}+(png?.count ?? 0)
        historyPush(self,size)
    }
    static func get(_ n:Int)->Clip?{
        historyGet(n) as? Clip
    }
}
// nspasteboard.org markers plus the older names that password managers and text expanders still write.
let privateMarkers:Set<String>=["org.nspasteboard.ConcealedType","org.nspasteboard.TransientType","org.nspasteboard.AutoGeneratedType",
    "com.agilebits.onepassword","de.petermaurer.TransientPasteboardType","com.typeit4me.clipping","Pasteboard generator type","net.antelle.keeweb"]
func capture(_ p:NSPasteboard,includeImages:Bool?=nil){
    guard let ts=p.types,!ts.contains(where:{privateMarkers.contains($0.rawValue)}) else{return}
    if !ts.contains(.fileURL),!ts.contains(.URL),ts.contains(.png) || ts.contains(.tiff){
        guard includeImages ?? (testing || !prefs.bool(forKey:"skipImages")) else{return}
        let png:Data
        if let data=p.data(forType:.png){
            guard data.count<budget*1024*1024 else{return}
            png=data
        }else{
            guard let data=p.data(forType:.tiff),data.count<16*1024*1024,
                  let rep=NSBitmapImageRep(data:data),let encoded=rep.representation(using:.png,properties:[:]),
                  encoded.count<budget*1024*1024 else{return}
            png=encoded
        }
        Clip(items:[],png:png).store()
    }else{
        let items=Item.read(p,images:false)
        if !items.isEmpty{Clip(items:items,png:nil).store()}
    }
}
@_cdecl("pollClipboard") func pollClipboard(){
    readChanges(.general)
}
func readChanges(_ p:NSPasteboard){
    guard !app.paused else{return}
    let change=p.changeCount
    guard change != app.last else{return}
    app.last=change
    autoreleasepool{capture(p)}
    app.refreshHistory()
}
class ClipButton:NSButton,NSDraggingSource {
    weak var clip:Clip?
    private var over=false
    private var tracking:NSTrackingArea?
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let tracking{removeTrackingArea(tracking)}
        tracking=NSTrackingArea(rect:bounds,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(tracking!)
    }
    override func mouseEntered(with event:NSEvent){over=true;needsDisplay=true}
    override func mouseExited(with event:NSEvent){over=false;needsDisplay=true}
    override func draw(_ r:NSRect){
        if let h=window as? History,h.ids.indices.contains(h.cursor),h.ids[h.cursor]==tag{
            NSColor.controlAccentColor.withAlphaComponent(0.28).setFill()
            NSBezierPath(roundedRect:bounds,xRadius:7,yRadius:7).fill()
        }
        (over ? NSColor.systemIndigo.withAlphaComponent(0.20):NSColor.labelColor.withAlphaComponent(0.045)).setFill()
        NSBezierPath(roundedRect:bounds,xRadius:7,yRadius:7).fill()
        super.draw(r)
    }
    override func mouseDown(with event:NSEvent){
        guard let clip=Clip.get(tag),let win=window else{return}
        while let e=win.nextEvent(matching:[.leftMouseUp,.leftMouseDragged]){
            if e.type == .leftMouseUp{
                if bounds.contains(convert(e.locationInWindow,from:nil)){clip.copyToClipboard();win.close()}
                return
            }
            guard hypot(e.locationInWindow.x-event.locationInWindow.x,e.locationInWindow.y-event.locationInWindow.y)>4 else{continue}
            var writers=clip.items.map{$0.writer}
            if let png=clip.png{
                let image=NSPasteboardItem();image.setData(png,forType:.png);writers=[image]
            }
            let point=convert(e.locationInWindow,from:nil)
            let dragging=writers.map{ writer -> NSDraggingItem in
                let item=NSDraggingItem(pasteboardWriter:writer)
                item.setDraggingFrame(NSRect(x:point.x-14,y:point.y-14,width:28,height:28),contents:image ?? symbol("doc"))
                return item
            }
            if !dragging.isEmpty{beginDraggingSession(with:dragging,event:e,source:self)}
            return
        }
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation{.copy}
}
class History:NSPanel,NSSearchFieldDelegate,NSWindowDelegate {
    func windowWillClose(_ notification:Notification){if app.historyWindow===self{app.historyWindow=nil}}
    override var canBecomeKey:Bool{true}
    override func sendEvent(_ event:NSEvent){
        if event.type == .keyDown,(search.currentEditor() as? NSTextView)?.hasMarkedText() != true{
            switch event.keyCode{
            case 125:navigate(1);return
            case 126:navigate(-1);return
            case 36,76:if !event.isARepeat{pasteCurrent()};return
            case 53:close();return
            default:break
            }
        }
        super.sendEvent(event)
    }
    var cursor=0
    // ids are buffer positions that shift on every copy, so remember the highlighted clip itself.
    weak var highlighted:Clip?
    var previous:NSRunningApplication?
    let hint=label("",12)
    let search=NSSearchField()
    let scroll=NSScrollView()
    var ids=[Int]()
    init(){
        super.init(contentRect:NSRect(x:0,y:0,width:380,height:406),styleMask:[.titled,.closable,.fullSizeContentView,.nonactivatingPanel],backing:.buffered,defer:false)
        level = .floating;hidesOnDeactivate=false;isReleasedWhenClosed=false;collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        delegate=self
        titlebarAppearsTransparent=true
        let body=GlassBody(frame:contentView!.bounds)
        installGlass(body,radius:22)
        search.frame=NSRect(x:12,y:330,width:356,height:28);search.delegate=self
        search.target=self;search.action=#selector(firstClip);search.sendsSearchStringImmediately=false
        body.addSubview(search)
        scroll.frame=NSRect(x:10,y:36,width:360,height:286);scroll.drawsBackground=false;scroll.hasVerticalScroller=true
        body.addSubview(scroll)
        scroll.contentView.postsBoundsChangedNotifications=true
        NotificationCenter.default.addObserver(self,selector:#selector(refreshRows),name:NSView.boundsDidChangeNotification,object:scroll.contentView)
        let tip=hint
        tip.frame=NSRect(x:16,y:8,width:350,height:20);tip.textColor = .secondaryLabelColor;body.addSubview(tip)
    }
    func show(){
        title="ClipNest  ·  "+tr("Lịch sử","History","历史","履歴")
        search.placeholderString=tr("Tìm trong clipboard","Search clipboard","搜索剪贴板","履歴を検索")
        previous=NSWorkspace.shared.frontmostApplication
        let paste=AXIsProcessTrusted() && previous?.processIdentifier != getpid()
        hint.stringValue=paste ? tr("↑ ↓ Chọn    ↩ Dán    + Thêm vào khay    Esc Đóng","↑ ↓ Select    ↩ Paste    + Shelf    Esc Close","↑ ↓ 选择    ↩ 粘贴    + 托盘    Esc 关闭","↑ ↓ 選択    ↩ 貼り付け    + 追加    Esc 閉じる"):tr("↑ ↓ Chọn    ↩ Sao chép    ⌘V Dán    Esc Đóng","↑ ↓ Select    ↩ Copy    ⌘V Paste    Esc Close","↑ ↓ 选择    ↩ 复制    ⌘V 粘贴    Esc 关闭","↑ ↓ 選択    ↩ コピー    ⌘V 貼り付け    Esc 閉じる")
        if !testing{pollClipboard()}
        search.stringValue="";reload()
        let pt=NSEvent.mouseLocation
        let area=(NSScreen.screens.first{$0.frame.contains(pt)} ?? NSScreen.main!).visibleFrame.insetBy(dx:8,dy:8)
        setFrameOrigin(NSPoint(x:max(area.minX,min(pt.x-45,area.maxX-frame.width)),y:max(area.minY,min(pt.y-frame.height+42,area.maxY-frame.height))))
        makeKeyAndOrderFront(nil);makeFirstResponder(search)
    }
    func controlTextDidChange(_ obj:Notification){reload()}
    @objc func firstClip(){if NSApp.currentEvent?.type == .keyDown,NSApp.currentEvent?.keyCode==36,let n=ids.first{selectClip(n)}}
    func selectClip(_ n:Int){Clip.get(n)?.copyToClipboard();close()}
    @objc func pick(_ b:NSButton){selectClip(b.tag)}
    @objc func erase(_ b:NSButton){historyRemove(b.tag);reload()}
    @objc func collect(_ b:NSButton){
        guard let c=Clip.get(b.tag) else{return}
        let p=app.panels.last(where:{$0.isVisible}) ?? app.create()
        if let png=c.png{
            let pb=NSPasteboard.withUniqueName();pb.setData(png,forType:.png);p.add(pb);pb.releaseGlobally()
        }else{
            for i in c.items where !p.model.items.contains(i){p.model.items.append(i)}
            p.render()
        }
        if frame.intersects(p.frame){p.show(at:NSPoint(x:frame.maxX+108,y:frame.maxY))}
    }
    private var reusable=[(ClipButton,NSButton,NSButton)]()
    private var updating=false
    private func makeRow()->(ClipButton,NSButton,NSButton){
        let b=ClipButton(title:"",target:self,action:#selector(pick(_:)))
        b.imagePosition = .imageLeading;b.imageScaling = .scaleProportionallyDown
        b.alignment = .left;b.lineBreakMode = .byTruncatingTail;b.isBordered=false;b.contentTintColor = .labelColor
        let plus=NSButton(image:symbol("plus.circle"),target:self,action:#selector(collect(_:)))
        let remove=NSButton(image:symbol("xmark"),target:self,action:#selector(erase(_:)))
        plus.isBordered=false;remove.isBordered=false
        return (b,plus,remove)
    }
    // keep: a background clipboard change must not move the highlighted clip, or Return pastes another one.
    func reload(keep:Bool=false){
        let current=keep ? highlighted:nil
        updating=true
        cursor=0
        let query=search.stringValue
        ids=(0..<historyCount()).filter{n in query.isEmpty || Clip.get(n)?.items.contains{$0.value.localizedCaseInsensitiveContains(query)}==true}
        if let current,let n=ids.firstIndex(where:{Clip.get($0)===current}){cursor=n}
        highlighted=ids.indices.contains(cursor) ? Clip.get(ids[cursor]):nil
        let doc=scroll.documentView ?? NSView()
        doc.setFrameSize(NSSize(width:340,height:max(286,CGFloat(ids.count)*40)))
        if scroll.documentView==nil{scroll.documentView=doc}
        for view in doc.subviews where view is NSTextField{view.removeFromSuperview()}
        if ids.isEmpty{
            let l=label(tr("Chưa có mục phù hợp","No matching clips","暂无匹配项","該当なし"),14)
            l.frame=NSRect(x:10,y:130,width:320,height:24);l.alignment = .center;doc.addSubview(l)
        }
        doc.scroll(NSPoint(x:0,y:doc.frame.height-286))
        updating=false
        if cursor>0{navigate(0)}else{refreshRows()}
    }
    @objc func refreshRows(){
        guard !updating,let doc=scroll.documentView else{return}
        let first=max(0,Int((doc.frame.height-doc.visibleRect.maxY)/40))
        let end=min(ids.count,Int(ceil((doc.frame.height-doc.visibleRect.minY)/40)))
        let length=max(0,end-first)
        while reusable.count<length{reusable.append(makeRow())}
        for (offset,row) in reusable.enumerated(){
            let (b,plus,remove)=row
            let k=first+offset
            guard k<end,let clip=Clip.get(ids[k]) else{
                b.removeFromSuperview();plus.removeFromSuperview();remove.removeFromSuperview()
                b.image=nil;b.title="";b.clip=nil;continue
            }
            if b.clip !== clip{
                b.clip=clip
                b.title="  "+String(clip.title.prefix(110))
                b.image=clip.png.flatMap(thumbnail) ?? clip.items.first?.icon
            }
            let y=doc.frame.height-CGFloat(k+1)*40
            b.frame=NSRect(x:0,y:y+3,width:275,height:34)
            plus.frame=NSRect(x:280,y:y+6,width:28,height:28)
            remove.frame=NSRect(x:310,y:y+6,width:28,height:28)
            for view in [b,plus,remove]{
                view.tag=ids[k]
                if view.superview==nil{doc.addSubview(view)}
            }
            b.needsDisplay=true
        }
    }

}
class StatusDrop:Target{
    override func mouseDown(with event:NSEvent){app.menu(self)}
    override func rightMouseDown(with event:NSEvent){app.menu(self)}
}
@_cdecl("openShelf") func openShelf(_ id:Int32){
    if id==3{if let h=app.historyWindow,h.isVisible {h.close()}else{app.history.show()};return}
    if id==2{_=app.fromClipboard(.general)}else{app.toggleShelf()}
}
class Agent:NSObject,NSApplicationDelegate {
    var panels=[Panel]()
    var recent=[Shelf]()
    var settings:Preferences?
    func preferences(){
        if settings==nil{settings=Preferences()}
        settings?.show()
    }
    func setPaused(_ off:Bool){
        paused=off;prefs.set(off,forKey:"paused")
        last=NSPasteboard.general.changeCount
        if !testing{watchClipboard(watching ? 1:0)}
    }
    var historyWindow:History?
    var history:History{
        if let h=historyWindow{return h}
        let h=History();historyWindow=h;return h
    }
    func refreshHistory(){
        if let h=historyWindow,h.isVisible{h.reload(keep:true)}
    }
    var hiddenShelves=[Shelf]()
    var dragTimer:Timer?
    var sharingDrag=false
    weak var automatic:Panel?
    func endDrag(){
        dragTimer?.invalidate();dragTimer=nil
        resetMotion()
        sharingDrag=false
        let panel=automatic
        automatic=nil
        guard panel != nil || panels.contains(where:{$0.shareStrip != nil}) else{return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16){[weak panel] in
            if !self.sharingDrag {self.panels.forEach{$0.hideActions()}}
            if let p=panel,p.isVisible,p.receiving==0,p.model.items.isEmpty,!p.model.pinned,!prefs.bool(forKey:"keepEmpty"){p.dismiss()}
        }
    }
    func setupDrag(){
        if let monitor{NSEvent.removeMonitor(monitor);self.monitor=nil}
        endDrag()
        let trigger=mode
        guard trigger != 2,!testing else{return}
        monitor=NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.leftMouseUp]){[weak self] e in
            guard let self else{return}
            self.endDrag()
            guard e.type == .leftMouseDown else{return}
            let paste=NSPasteboard(name:.drag)
            let initial=paste.changeCount
            let start=NSEvent.mouseLocation
            var validDrag=false
            var previous=start
            let timer=Timer(timeInterval:0.02,repeats:true){[weak self] timer in
                guard let self else{timer.invalidate();return}
                guard NSEvent.pressedMouseButtons & 1 != 0 else{self.endDrag();return}
                guard !self.sharingDrag else{return}
                let pt=NSEvent.mouseLocation
                guard pt != previous else{return}
                previous=pt
                if !validDrag{
                    guard hypot(pt.x-start.x,pt.y-start.y)>5,paste.changeCount != initial,
                          paste.availableType(from:types) != nil else{return}
                    validDrag=true
                }
                if trigger==1 && shake(pt.x,pt.y,ProcessInfo.processInfo.systemUptime)==0{return}
                self.sharingDrag=true
                let visible=self.panels.filter{$0.isVisible}
                if !visible.isEmpty{visible.forEach{$0.showActions()};return}
                let p=self.create()
                self.automatic=p
                p.show(at:NSPoint(x:pt.x+118,y:pt.y+36));p.showActions()
            }
            timer.tolerance=0.003
            self.dragTimer=timer
            RunLoop.main.add(timer,forMode:.common)
        }
    }
    func fromClipboard(_ pb:NSPasteboard)->Bool{
        let input=Item.read(pb)
        guard !input.isEmpty else{return false}
        var s=Shelf()
        for item in input where !s.items.contains(item){s.items.append(item)}
        create(s);return true
    }
    var last=0
    var status:NSStatusItem!
    var monitor:Any?
    var expirationTimer:Timer?
    var paused=UserDefaults.standard.bool(forKey:"paused")
    func save(){
        do{
            try fm.createDirectory(at:home,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try JSONEncoder().encode(hiddenShelves + panels.map{$0.model}.filter{$0.pinned}).write(to:state,options:.atomic)
            // Pinned text and images are personal: readable by this user only.
            try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:state.path)
            try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:home.path)
        }catch{NSApp.presentError(error)}
    }
    // Copies of raw images and promised files are only needed while a shelf shows them.
    // At launch only pinned shelves exist, so anything they do not reference is left over.
    static func cleanStorage(_ root:URL,keeping shelves:[Shelf]){
        let keep=Set(shelves.flatMap{$0.items.compactMap{$0.url?.resolvingSymlinksInPath().path}})
        for name in ["Images","Imports"]{
            let folder=root.appendingPathComponent(name)
            guard let entries=try? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil) else{continue}
            for entry in entries{
                let path=entry.resolvingSymlinksInPath().path
                if keep.contains(path) || keep.contains(where:{$0.hasPrefix(path+"/")}){continue}
                try? fm.removeItem(at:entry)
            }
        }
    }
    var screenAsleep=false
    var sessionInactive=false
    var watching:Bool{!paused && !screenAsleep && !sessionInactive}
    func watchPower(){
        let center=NSWorkspace.shared.notificationCenter
        let events:[(NSNotification.Name,(Agent)->Void)]=[
            (NSWorkspace.screensDidSleepNotification,{$0.screenAsleep=true}),
            (NSWorkspace.screensDidWakeNotification,{$0.screenAsleep=false}),
            (NSWorkspace.sessionDidResignActiveNotification,{$0.sessionInactive=true}),
            (NSWorkspace.sessionDidBecomeActiveNotification,{$0.sessionInactive=false}),
        ]
        for (name,change) in events{
            center.addObserver(forName:name,object:nil,queue:.main){[weak self] _ in
                guard let self else{return}
                let before=self.watching
                change(self)
                guard before != self.watching else{return}
                watchClipboard(self.watching ? 1:0)
                if self.watching{pollClipboard()}
            }
        }
    }
    @discardableResult func create(_ s:Shelf=Shelf())->Panel{
        let p=Panel(s);panels.append(p);p.show(at:NSEvent.mouseLocation);return p
    }
    func menu(_ view:NSView){
        let m=Menu()
        let keys=Shortcuts.shared
        m.action(tr("Mở / ẩn khay","Toggle shelf","显示或隐藏托盘","シェルフの表示切替")+keys.hint(0)){self.toggleShelf()}
        m.action(tr("Khay mới","New shelf","新托盘","新規シェルフ")){self.create().makeKey()}
        m.action(tr("Lịch sử clipboard","Clipboard history","剪贴板历史","履歴")+keys.hint(2)){openShelf(3)}
        m.action(tr("Tạo khay từ clipboard","Shelf from clipboard","从剪贴板创建","クリップボードから作成")+keys.hint(1)){openShelf(2)}
        m.addItem(.separator())
        for (i,s) in hiddenShelves.enumerated(){
            m.action("◆  "+s.title+"  ·  "+String(s.items.count)){self.create(self.hiddenShelves.remove(at:i))}
        }
        for p in panels{
            m.action((p.model.pinned ? "◆  ":"")+p.model.title+"  ·  \(p.model.items.count)"){p.show(at:NSEvent.mouseLocation)}
        }
        for (i,s) in recent.enumerated(){
            m.action("↶  "+(s.items.first?.name.prefix(30).description ?? s.title)){self.create(self.recent.remove(at:i))}
        }
        m.addItem(.separator())
        m.action(paused ? tr("Tiếp tục ghi","Resume history","继续记录","再開"):tr("Tạm dừng ghi","Pause history","暂停记录","一時停止")){
            self.setPaused(!self.paused);self.settings?.show()
        }
        m.action(tr("Xóa lịch sử clipboard…","Clear history…","清空历史…","履歴を消去…")){
            self.clearHistory()
        }
        m.action(tr("Cài đặt…","Settings…","设置…","設定…")+"    ⌘,"){self.preferences()}
        m.action(tr("Thoát","Quit","退出","終了")+" ClipNest"){NSApp.terminate(nil)}
        m.popUp(positioning:nil,at:.zero,in:view)
    }
    func applicationDidFinishLaunching(_ notification:Notification){
        if !testing && prefs.object(forKey:"lang")==nil{prefs.set(language,forKey:"lang")}
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        let b=status.button!;b.image=symbol("tray.full");b.toolTip="ClipNest"
        let target=StatusDrop(frame:b.bounds);target.autoresizingMask=[.width,.height]
        target.drop={pb in let panel=self.create();if panel.add(pb){return true};panel.dismiss();return false};b.addSubview(target)
        historyLimit(budget)
        Shortcuts.shared.install()
        applyHistoryLimits()
        installLocalKeys()
        if !testing && !prefs.bool(forKey:"loginSetup19"){
            if SMAppService.mainApp.status == .notRegistered || SMAppService.mainApp.status == .notFound{
                do{try SMAppService.mainApp.register()}catch{NSLog("ClipNest login: %@",error.localizedDescription)}
            }
            prefs.set(true,forKey:"loginSetup19")
        }
        last=NSPasteboard.general.changeCount
        if !testing{watchClipboard(paused ? 0:1);watchPower()}
        if !testing{
            let data=try? Data(contentsOf:state)
            let list=data.flatMap{try? JSONDecoder().decode([Shelf].self,from:$0)}
            if let list{hiddenShelves=list.filter{colors.indices.contains($0.color)}}
            // Never clean up next to a shelf file that exists but could not be read.
            if data==nil || list != nil{Agent.cleanStorage(home,keeping:list ?? [])}
            try? fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:home.path)
            if data != nil{try? fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:state.path)}
        }
        if !testing && !prefs.bool(forKey:"shake2DefaultApplied"){
            if mode==0{prefs.set(1,forKey:"mode")}
            prefs.set(true,forKey:"shake2DefaultApplied")
        }
        setupDrag()
        if CommandLine.arguments.contains("--verify-startup"){
            print("Registered slots",Shortcuts.shared.active.sorted(),"login",SMAppService.mainApp.status.rawValue,"accessibility",AXIsProcessTrusted())
            NSApp.terminate(nil);return
        }
        if CommandLine.arguments.contains("--test"){
            Timer.scheduledTimer(withTimeInterval:0.05,repeats:false){_ in self.test()}
        }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{preferences();return true}
    func test(){
        precondition(panels.isEmpty && historyWindow==nil && settings==nil)
        let empty=NSPasteboard.withUniqueName()
        precondition(!fromClipboard(empty) && panels.isEmpty)
        empty.releaseGlobally()
        let initialLanguage=language
        for index in languages.indices{
            language=index
            preferences()
            let languageMenu=settings!.body!.subviews.compactMap{$0 as? NSPopUpButton}.first{$0.tag==5}!
            precondition(languageMenu.titleOfSelectedItem==languages[index])
            print("PASS",languages[index],settings!.title)
        }
        language=initialLanguage
        preferences()
        precondition(settings!.isVisible)
        let root=settings!.body!

        settings!.displayIfNeeded()
        let shot=root.bitmapImageRepForCachingDisplay(in:root.bounds)!
        root.cacheDisplay(in:root.bounds,to:shot)
        try! shot.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/settings.png"))
        let switches=root.subviews.compactMap{$0 as? NSSwitch}
        precondition(switches.count==5)
        precondition(!Shortcuts.shared.assign(Binding.defaults[2],at:0))
        precondition(Shortcuts.shared.list==Binding.defaults)
        let recorder=root.subviews.compactMap{$0 as? NSButton}.first{$0.title==Binding.defaults[0].title}!
        settings!.record(recorder)
        let keyEvent=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[.control,.option],timestamp:0,windowNumber:settings!.windowNumber,context:nil,characters:"j",charactersIgnoringModifiers:"j",isARepeat:false,keyCode:38)!
        settings!.sendEvent(keyEvent)
        precondition(Shortcuts.shared.list[0]==Binding(code:38,mods:6144))
        precondition(Shortcuts.shared.assign(Binding.defaults[0],at:0))
        settings!.close()
        precondition(settings==nil)
        create()
        let p=NSPasteboard.withUniqueName()
        p.setString("test",forType:.string);capture(p);capture(p);precondition(historyCount()==1)
        precondition(historyWindow==nil)
        let panel=panels.first!;precondition(panel.add(p));precondition(panel.add(p));precondition(panel.model.items.count==1)
        p.clearContents();p.setString("secret",forType:.string);p.setString("1",forType:.init("org.nspasteboard.ConcealedType"));capture(p);precondition(historyCount()==1)
        for marker in ["de.petermaurer.TransientPasteboardType","com.typeit4me.clipping","Pasteboard generator type"]{
            p.clearContents();p.setString("typed",forType:.string);p.setString("",forType:.init(marker));capture(p);precondition(historyCount()==1)
        }
        p.clearContents();p.writeObjects([URL(fileURLWithPath:"/tmp") as NSURL]);capture(p);precondition(Clip.get(0)?.items.first?.kind==0)
        precondition(panel.add(p));precondition(panel.model.items.count==2)
        for n in 1...105{Clip(items:[Item(value:String(n),kind:2)],png:nil).store()}
        precondition(historyCount()==100);precondition(Clip.get(0)?.title=="105")
        history.show();history.search.stringValue="105";history.reload();precondition(history.ids.count==1)
        p.clearContents()
        let png=try! Data(contentsOf:URL(fileURLWithPath:".build/ClipNest.iconset/icon_32x32.png"))
        p.setData(png,forType:.png)
        capture(p,includeImages:false);precondition(Clip.get(0)?.png==nil)
        capture(p);capture(p);precondition(Clip.get(0)?.png==png && Clip.get(1)?.png==nil)
        p.clearContents();p.setString("https://example.org/",forType:.URL);capture(p);precondition(Clip.get(0)?.items.first?.kind==1)
        history.search.stringValue="";history.reload()
        for (index,win) in [panel as NSWindow,history as NSWindow].enumerated(){

            win.displayIfNeeded()
            let v=win.contentView!
            let rep=v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/test-\(index).png"))
        }
        for axis in 0...1{
            resetMotion()
            for (i,d) in [0.0,20,40,30,10,0,25,35,40].enumerated(){
                precondition(shake(axis==0 ? d:0,axis==1 ? d:0,Double(i)*0.04)==(i==8 ? 1:0))
            }
        }
        resetMotion()
        for i in 0...100{precondition(shake(Double(i)*10,0,Double(i)*0.04)==0)}
        resetMotion()
        for i in 0...80{
            let x:Double=i<5 || i>75 ? (i%2==0 ? 0:40):0
            precondition(shake(x,0,Double(i)*0.04)==0)
        }
        resetMotion()
        for (i,x) in [0,11,15,8,2,0,5,13,15].enumerated(){
            precondition(shake(Double(x),0,Double(i)*0.04)==(i==8 ? 1:0))
        }
        resetMotion()
        for i in 0...40{precondition(shake(Double(i%9),0,Double(i)*0.02)==0)}
        resetMotion()
        print("PASS small shakes, jitter and 0.32s horizontal and vertical shake, straight drag, interrupted shake")
        let down=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:history.windowNumber,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:125)!
        history.sendEvent(down);precondition(history.cursor==1)
        history.navigate(9);precondition(history.cursor==10)
        history.navigate(-20);precondition(history.cursor==0)
        let doc=history.scroll.documentView!
        precondition(doc.subviews.count==24)
        doc.scroll(.zero);history.refreshRows()
        precondition(doc.subviews.count==24 && doc.subviews.contains{$0.tag==99})
        historyWindow?.close()
        precondition(historyWindow==nil)
        historyCapacity(25);precondition(historyCount()==25);historyCapacity(100)
        historyClear();precondition(historyCount()==0)
        let initialPaused=paused
        paused=true;last=p.changeCount
        p.clearContents();p.setString("skipped",forType:.string)
        readChanges(p);precondition(historyCount()==0)
        last=p.changeCount;paused=false
        readChanges(p);precondition(historyCount()==0)
        p.clearContents();p.setString("Café mẫu",forType:.string)
        readChanges(p);readChanges(p);precondition(historyCount()==1)
        history.show();history.search.stringValue="CAFÉ";history.reload()
        precondition(history.ids==[0])
        let plus=NSButton();plus.tag=0
        history.collect(plus)
        precondition(panel.model.items.last?.value=="Café mẫu")
        history.erase(plus);precondition(historyCount()==0 && history.ids.isEmpty)
        for n in 1...30{Clip(items:[Item(value:"keep \(n)",kind:2)],png:nil).store()}
        history.search.stringValue="";history.reload();history.navigate(20)
        let highlighted=Clip.get(history.ids[history.cursor])
        p.clearContents();p.setString("arrived",forType:.string);readChanges(p)
        precondition(history.cursor==21 && Clip.get(history.ids[history.cursor])===highlighted)
        history.search.stringValue="";history.reload();precondition(history.cursor==0)
        historyClear()
        history.close();paused=initialPaused
        print("PASS pause resume, immediate refresh, image filtering, Unicode, add to shelf, erase and clear, steady selection")
        let store=URL(fileURLWithPath:".build/storage-test").absoluteURL
        try? fm.removeItem(at:store)
        let kept=store.appendingPathComponent("Images/kept.png"),stale=store.appendingPathComponent("Images/stale.png")
        let promised=store.appendingPathComponent("Imports/A/kept.pdf"),abandoned=store.appendingPathComponent("Imports/B/stale.pdf")
        for file in [kept,stale,promised,abandoned]{
            try! fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try! Data("x".utf8).write(to:file)
        }
        Agent.cleanStorage(store,keeping:[Shelf(items:[Item(value:kept.path,kind:0),Item(value:promised.path,kind:0)],pinned:true)])
        precondition(fm.fileExists(atPath:kept.path) && fm.fileExists(atPath:promised.path))
        precondition(!fm.fileExists(atPath:stale.path) && !fm.fileExists(atPath:abandoned.deletingLastPathComponent().path))
        try? fm.removeItem(at:store)
        print("PASS private markers, leftover images and imports removed, pinned files kept")
        historyLimit(1)
        let huge=Data(repeating:1,count:1024*1024+1)
        Clip(items:[],png:huge).store()
        precondition(historyCount()==0)
        openShelf(1);precondition(!panel.isVisible)
        openShelf(1);precondition(panel.isVisible)
        panel.model.items=[]
        let fixture=URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent(".build")
        let pdf=fixture.appendingPathComponent("sample.pdf")
        try! panel.tray.dataWithPDF(inside:panel.tray.bounds).write(to:pdf)
        let files=[fixture.appendingPathComponent("ClipNest.iconset/icon_256x256.png"),pdf,fixture.deletingLastPathComponent().appendingPathComponent("Input.c"),fixture.deletingLastPathComponent().appendingPathComponent("README.md"),fixture]
        for (index,file) in files.enumerated(){
            precondition(fm.fileExists(atPath:file.path))
            p.clearContents();precondition(p.writeObjects([file as NSURL]))
            if !panel.tray.drop!(p){fatalError("index=\(index) types=\(String(describing:p.types)) url=\(String(describing:p.string(forType:.fileURL)))")}
            precondition(panel.model.items.count==index+1 && panel.model.items.last?.value==file.path)
        }
        panel.toggleGrid()
        panel.selected=Set(files.prefix(2).map{$0.path});panel.updateSelection()
        precondition(panel.archiveItems.count==2)
        let zipTest=fixture.appendingPathComponent(UUID().uuidString)
        let folder=zipTest.appendingPathComponent("Notes")
        try! fm.createDirectory(at:folder,withIntermediateDirectories:true)
        try! Data("sample".utf8).write(to:folder.appendingPathComponent("sample.txt"))
        try! Archive.write(panel.archiveItems,to:zipTest.appendingPathComponent("selection.zip"))
        let all=panel.archiveItems+[Item(value:folder.path,kind:0),Item(value:"abc",kind:2),Item(value:"def",kind:2),Item(value:"https://example.org",kind:1)]
        try! Archive.write(all,to:zipTest.appendingPathComponent("mixed.zip"))
        print("ZIPTEST",zipTest.path)
        panel.showActions()
        precondition((panel.shareStrip?.isVisible==true) == !prefs.bool(forKey:"disableShare"))
        for action in ShareAction.allCases{action.open(Array(panel.model.items.prefix(1)))}
        panel.hideActions()
        precondition(panel.shareStrip==nil)
        RunLoop.current.run(until:Date().addingTimeInterval(0.4))
        let grid=panel.tray
        let shotGrid=grid.bitmapImageRepForCachingDisplay(in:grid.bounds)!
        grid.cacheDisplay(in:grid.bounds,to:shotGrid)
        try! shotGrid.representation(using:.png,properties:[:])!.write(to:fixture.appendingPathComponent("grid.png"))
        panel.changeLayout();precondition(panel.grid?.visible.count==5);panel.changeLayout()
        p.clearContents();p.setString(URL(fileURLWithPath:"Input.h").absoluteString,forType:.URL)
        precondition(panel.tray.drop!(p) && panel.model.items.last?.kind==0)
        panel.toggleGrid()
        panel.model.items=[]
        p.clearContents();p.writeObjects(files.map{$0 as NSURL})
        precondition(panel.tray.drop!(p) && panel.model.items.count==files.count)
        p.clearContents();p.setPropertyList(["/tmp/sample.abc"],forType:legacyFiles)
        precondition(panel.tray.drop!(p) && panel.model.items.last?.value=="/tmp/sample.abc")
        print("PASS sequential image PDF C README folder, grid URL, mixed batch and legacy")
        for n in [0,1,2,4,100]{
            panel.model.items=Array([Item(value:URL(fileURLWithPath:".build/ClipNest.iconset/icon_256x256.png").path,kind:0),Item(value:"https://example.org/",kind:1),Item(value:"Ghi chú cuộc họp",kind:2),Item(value:"/System/Library",kind:0)].prefix(n))
            if n==2{panel.model.items=files.prefix(2).map{Item(value:$0.path,kind:0)}}
            if n==100{panel.model.items=(1...100).map{Item(value:String($0),kind:2)}}
            panel.render()
            precondition(panel.frame.size==NSSize(width:196,height:196))
            RunLoop.current.run(until:Date().addingTimeInterval(0.35))
            panel.displayIfNeeded()
            if n==100 {
                panel.toggleGrid()
                let list=panel.tray.subviews.compactMap{$0 as? NSScrollView}.first!.documentView as! ShelfList
                precondition(list.visible.count==6)
                list.scroll(NSPoint(x:0,y:3584));list.updateRows()
                precondition(list.visible[99] != nil && list.visible.count==4)
            }
            let v=panel.tray
            let rep=v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/shelf-\(n).png"))
        }
        panel.model.pinned=true
        panel.dismiss()
        precondition(panels.isEmpty && hiddenShelves.count==1)
        print("PASS silent startup settings empty paste release budget history privacy dedup search limit files shelf shake hotkeys navigation")
        p.releaseGlobally();NSApp.terminate(nil)
    }
}
let application=NSApplication.shared
let app=Agent()
application.delegate=app
application.run()
