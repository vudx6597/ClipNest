import Cocoa

struct Binding:Codable,Equatable {
    let code:UInt32
    let mods:UInt32
    static let defaults=[Binding(code:49,mods:2048),Binding(code:9,mods:2560),Binding(code:9,mods:2048)]
    static let labels:[UInt32:String]=[0:"A",1:"S",2:"D",3:"F",4:"H",5:"G",6:"Z",7:"X",8:"C",9:"V",11:"B",12:"Q",13:"W",14:"E",15:"R",16:"Y",17:"T",18:"1",19:"2",20:"3",21:"4",22:"6",23:"5",24:"=",25:"9",26:"7",27:"-",28:"8",29:"0",30:"]",31:"O",32:"U",33:"[",34:"I",35:"P",37:"L",38:"J",39:"'",40:"K",41:";",42:"\\",43:",",44:"/",45:"N",46:"M",47:".",49:"Space",50:"`",123:"←",124:"→",125:"↓",126:"↑"]
    var title:String{
        var result=""
        for (bit,glyph) in [(4096,"⌃"),(2048,"⌥"),(512,"⇧"),(256,"⌘")] where mods & UInt32(bit) != 0{result+=glyph}
        return result+" "+(Self.labels[code] ?? "?")
    }
    static func from(_ event:NSEvent)->Binding?{
        let code=UInt32(event.keyCode)
        var mods:UInt32=0
        for (flag,mask) in [(NSEvent.ModifierFlags.control,4096),(.option,2048),(.shift,512),(.command,256)] where event.modifierFlags.contains(flag){mods |= UInt32(mask)}
        guard labels[code] != nil,mods & 6400 != 0 else{return nil}
        if mods==256 && [0,6,7,8,9,12,13,43].contains(code){return nil}
        return Binding(code:code,mods:mods)
    }
}
final class Shortcuts {
    static let shared=Shortcuts()
    var list=Binding.defaults
    var active:Set<Int>=[]
    init(){
        if !testing,let data=prefs.data(forKey:"bindings"),let saved=try? JSONDecoder().decode([Binding].self,from:data),saved.count==3{list=saved}
    }
    func pause(){clearShortcuts();active.removeAll()}
    func install(){
        pause()
        for (i,b) in list.enumerated(){
            if testing || bindShortcut(Int32(i),b.code,b.mods) != 0 {active.insert(i)}
        }
    }
    func assign(_ binding:Binding,at i:Int)->Bool{
        let old=list
        guard !list.indices.contains(where:{$0 != i && list[$0]==binding}) else{install();return false}
        list[i]=binding;install()
        guard active.contains(i) else{list=old;install();return false}
        if !testing{prefs.set(try? JSONEncoder().encode(list),forKey:"bindings")}
        return true
    }
    func hint(_ i:Int)->String{active.contains(i) ? "    "+list[i].title:""}
}

extension Agent {
    func toggleShelf(){
        if let p=panels.last(where:{$0.isVisible}){
            p.orderOut(nil);p.hideActions();return
        }
        let p=panels.last ?? create()
        p.show(at:NSEvent.mouseLocation)
        p.makeKey()
    }
    func clearHistory(){
        let a=NSAlert();a.messageText=tr("Xóa toàn bộ lịch sử?","Clear all history?","清空历史？","履歴を消去？")
        a.addButton(withTitle:"OK");a.addButton(withTitle:tr("Hủy","Cancel","取消","キャンセル"))
        if a.runModal() == .alertFirstButtonReturn{last=NSPasteboard.general.changeCount;historyClear();refreshHistory()}
    }
    func installLocalKeys(){
        _=NSEvent.addLocalMonitorForEvents(matching:.keyDown){event in
            if let s=self.settings,s.recording != nil,s.isKeyWindow{return event}
            guard NSApp.modalWindow==nil else{return event}
            if event.modifierFlags.contains(.command),event.keyCode==43{self.preferences();return nil}
            if event.keyCode==53{
                if let p=event.window as? Panel{p.orderOut(nil);p.hideActions();return nil}
                if let w=event.window,w is Preferences || w is History{w.close();return nil}
            }
            return event
        }
    }
    func applyHistoryLimits(){
        expirationTimer?.invalidate();expirationTimer=nil
        historyCapacity(testing ? 100:clipCount)
        if !testing && expiry>0{
            expireHistory(expiry)
            let timer=Timer.scheduledTimer(withTimeInterval:30,repeats:true){[weak self] _ in
                let n=historyCount();expireHistory(expiry)
                if n != historyCount(){self?.refreshHistory()}
            }
            timer.tolerance=3;expirationTimer=timer
        }
        refreshHistory()
    }
}

extension History {
    func navigate(_ delta:Int){
        guard !ids.isEmpty,let doc=scroll.documentView else{return}
        cursor=min(max(0,cursor+delta),ids.count-1)
        highlighted=Clip.get(ids[cursor])
        doc.scrollToVisible(NSRect(x:0,y:doc.frame.height-CGFloat(cursor+1)*40,width:1,height:40))
        refreshRows()
        for case let b as ClipButton in doc.subviews{b.needsDisplay=true}
    }
    func pasteCurrent(){
        guard ids.indices.contains(cursor),let clip=Clip.get(ids[cursor]) else{return}
        let target=previous
        clip.copyToClipboard()
        let change=NSPasteboard.general.changeCount
        close()
        guard !testing,let target,target.processIdentifier != getpid(),AXIsProcessTrusted() else{return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.12){
            guard !target.isTerminated,NSWorkspace.shared.frontmostApplication?.processIdentifier==target.processIdentifier,
                  NSPasteboard.general.changeCount==change else{return}
            for down in [true,false]{
                let key=CGEvent(keyboardEventSource:nil,virtualKey:9,keyDown:down)
                key?.flags = .maskCommand;key?.postToPid(target.processIdentifier)
            }
        }
    }
}
