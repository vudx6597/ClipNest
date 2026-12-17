import AppKit
let root=".build/ClipNest.iconset/"
try FileManager.default.createDirectory(atPath:root,withIntermediateDirectories:true)
for n in [16,32,128,256,512]{
 for s in [1,2]{
    let w=n*s
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:w,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)!
    let t=NSAffineTransform();t.scale(by:CGFloat(w)/100);t.concat()
    let bg=NSBezierPath(roundedRect:NSRect(x:6,y:6,width:88,height:88),xRadius:21,yRadius:21)
    NSGradient(starting:.systemIndigo,ending:.systemTeal)!.draw(in:bg,angle:48)
    func box(_ x:Int,_ y:Int,_ a:Int,_ b:Int,_ r:CGFloat,_ c:NSColor){
        c.setFill();NSBezierPath(roundedRect:NSRect(x:x,y:y,width:a,height:b),xRadius:r,yRadius:r).fill()
    }
    box(30,30,40,45,6,.white);box(40,70,20,9,4,.systemIndigo)
    box(37,58,26,4,2,.systemTeal);box(37,50,18,4,2,.systemTeal)
    box(19,21,62,22,8,.white);box(37,34,26,10,5,.systemIndigo)
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:root+"icon_\(n)x\(n)"+(s==2 ? "@2x":"")+".png"))
 }
}
