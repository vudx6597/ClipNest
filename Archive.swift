import AppKit
import UniformTypeIdentifiers

enum Archive {
    static func write(_ items:[Item],to output:URL,replace:Bool=false)throws{
        guard !items.isEmpty else{throw CocoaError(.fileReadUnknown)}
        let temp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let contents=temp.appendingPathComponent("Contents")
        let archive=temp.appendingPathComponent("Shelf.zip")
        let sources=items.compactMap{$0.url?.resolvingSymlinksInPath().standardizedFileURL.path}
        let destination=output.resolvingSymlinksInPath().standardizedFileURL.path
        let staging=temp.resolvingSymlinksInPath().standardizedFileURL.path
        guard !sources.contains(where:{$0==destination || $0=="/" || staging.hasPrefix($0+"/")}) else{
            throw CocoaError(.fileWriteInvalidFileName)
        }
        try fm.createDirectory(at:contents,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        defer{try? fm.removeItem(at:temp)}
        for item in items{_=try item.export(to:contents)}
        let task=Process()
        task.executableURL=URL(fileURLWithPath:"/usr/bin/zip")
        task.currentDirectoryURL=contents
        task.arguments=["-q","-r","-y","-MM",archive.path,"."]
        try task.run();task.waitUntilExit()
        guard task.terminationStatus==0 else{throw CocoaError(.fileWriteUnknown)}
        if replace && fm.fileExists(atPath:output.path){
            _=try fm.replaceItemAt(output,withItemAt:archive)
        }else{try fm.moveItem(at:archive,to:output)}
    }
}

extension Panel {
    var archiveItems:[Item]{expanded && !selected.isEmpty ? chosen:model.items}
    func compressShelf(){
        let items=archiveItems
        guard !items.isEmpty else{return}
        let save=NSSavePanel()
        save.allowedContentTypes=[.zip]
        save.title=tr("Nén thành ZIP","Create ZIP","压缩为 ZIP","ZIP に圧縮")
        let name=items.count==1 ? items.first?.url?.deletingPathExtension().lastPathComponent:nil
        save.nameFieldStringValue=(name ?? "ClipNest")+".zip"
        NSApp.activate(ignoringOtherApps:true)
        guard save.runModal() == .OK,let url=save.url else{return}
        let replace=fm.fileExists(atPath:url.path)
        DispatchQueue.global(qos:.userInitiated).async{
            do{
                try Archive.write(items,to:url,replace:replace)
                DispatchQueue.main.async{NSWorkspace.shared.activateFileViewerSelecting([url])}
            }catch{DispatchQueue.main.async{NSApp.presentError(error)}}
        }
    }
}
