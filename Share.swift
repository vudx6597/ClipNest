import AppKit

enum ShareAction:Int,CaseIterable {
    case airDrop, mail, messages
    var title:String {["AirDrop","Mail","Messages"][rawValue]}
    var service:NSSharingService.Name {[.sendViaAirDrop,.composeEmail,.composeMessage][rawValue]}
    var icon:String {["antenna.radiowaves.left.and.right","envelope.fill","message.fill"][rawValue]}
    var color:NSColor {[.systemBlue,.systemBlue,.systemGreen][rawValue]}
    func open(_ items:[Item]){
        guard !items.isEmpty else{return}
        let payload:[Any]=items.map{ item in
            if let file=item.url{return file as NSURL}
            if item.kind==1,let url=URL(string:item.value){return url as NSURL}
            return item.value as NSString
        }
        let service=NSSharingService(named:self.service)
        let ready=service?.canPerform(withItems:payload) == true
        if testing {
            print("Share test",title,"items",items.count,"available",ready)
            return
        }
        guard let service,ready else{
            let alert=NSAlert()
            alert.messageText=title
            alert.informativeText=tr("Dịch vụ không khả dụng hoặc không hỗ trợ nội dung này.","Service unavailable or content unsupported.","服务不可用或不支持此内容。","サービスを利用できないか、未対応の内容です。")
            alert.runModal();return
        }
        ShareSession.start(service,payload)
    }
}

private final class ShareSession:NSObject,NSSharingServiceDelegate {
    static var active=[ObjectIdentifier:NSSharingService]()
    static let delegate=ShareSession()
    static func start(_ service:NSSharingService,_ items:[Any]){
        active[ObjectIdentifier(service)]=service
        service.delegate=delegate
        NSApp.activate(ignoringOtherApps:true)
        service.perform(withItems:items)
    }
    func sharingService(_ sharingService:NSSharingService,didShareItems items:[Any]){
        Self.active.removeValue(forKey:ObjectIdentifier(sharingService))
    }
    func sharingService(_ sharingService:NSSharingService,didFailToShareItems items:[Any],error:Error){
        Self.active.removeValue(forKey:ObjectIdentifier(sharingService))
        if (error as NSError).code != NSUserCancelledError {NSApp.presentError(error)}
    }
}

private final class ShareZone:Target {
    let action:ShareAction
    let glyph:NSImageView
    let caption:NSTextField
    init(_ action:ShareAction){
        self.action=action
        glyph=NSImageView(image:NSImage(systemSymbolName:action.icon,accessibilityDescription:action.title) ?? NSImage(named:NSImage.shareTemplateName)!)
        caption=label(action.title,10,true)
        super.init(frame:NSRect(x:CGFloat(action.rawValue*64+3),y:3,width:64,height:54))
        glyph.frame=NSRect(x:21,y:24,width:22,height:22)
        glyph.imageScaling = .scaleProportionallyUpOrDown
        glyph.contentTintColor=action.color
        caption.frame=NSRect(x:0,y:4,width:64,height:16)
        caption.alignment = .center
        addSubview(glyph);addSubview(caption)
        setAccessibilityLabel(action.title)
    }
    required init?(coder:NSCoder){fatalError()}
    override func hitTest(_ point:NSPoint)->NSView?{frame.contains(point) ? self:nil}
    override func draw(_ rect:NSRect){
        if highlight{
            action.color.withAlphaComponent(0.24).setFill()
            let path=NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:14,yRadius:14)
            path.fill();action.color.setStroke();path.lineWidth=1.5;path.stroke()
        }
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        highlight=false
        if testing {print("DROP",action.title)}
        let row=sender.draggingSource as? Row
        let input=row?.dragged ?? Item.read(sender.draggingPasteboard)
        guard !input.isEmpty else{return false}
        row?.sharing=true
        DispatchQueue.main.async{[action] in action.open(input)}
        return true
    }
}

final class ShareStrip:NSPanel,NSWindowDelegate {
    private var zones=[ShareZone]()
    private func zone(_ sender:NSDraggingInfo)->ShareZone{
        let x=sender.draggingLocation.x
        let n=max(0,min(2,Int((x-3)/64)))
        for (index,z) in zones.enumerated() where index != n{z.highlight=false}
        return zones[n]
    }
    @objc func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation{zone(sender).draggingEntered(sender)}
    @objc func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation{zone(sender).draggingUpdated(sender)}
    @objc func draggingExited(_ sender:NSDraggingInfo?){zones.forEach{$0.highlight=false}}
    @objc func prepareForDragOperation(_ sender:NSDraggingInfo)->Bool{zone(sender).prepareForDragOperation(sender)}
    @objc func performDragOperation(_ sender:NSDraggingInfo)->Bool{zone(sender).performDragOperation(sender)}
    @objc func concludeDragOperation(_ sender:NSDraggingInfo?){draggingExited(sender)}

    init(parent:Panel){
        let area=(parent.screen ?? NSScreen.main)!.visibleFrame
        let y=parent.frame.minY-66
        let rect=NSRect(x:parent.frame.midX-99,y:y>=area.minY ? y:parent.frame.maxY+6,width:198,height:60)
        super.init(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed=false;level = .floating;hidesOnDeactivate=false
        collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        let body=GlassBody(frame:NSRect(origin:.zero,size:rect.size))
        installGlass(body,radius:21)
        for action in ShareAction.allCases{
            let zone=ShareZone(action)
            zones.append(zone);body.addSubview(zone)
            zone.unregisterDraggedTypes()
            zone.subviews.forEach{$0.unregisterDraggedTypes()}
        }
        delegate=self;registerForDraggedTypes(types)
        parent.addChildWindow(self,ordered:.above)
        orderFrontRegardless()
    }
}
extension Panel {
    func showActions(){
        if !prefs.bool(forKey:"disableShare") && shareStrip==nil && isVisible {shareStrip=ShareStrip(parent:self)}
    }
    func hideActions(){
        guard let strip=shareStrip else{return}
        removeChildWindow(strip);strip.orderOut(nil);shareStrip=nil
    }
}
