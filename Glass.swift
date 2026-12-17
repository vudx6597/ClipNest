import AppKit

// Keep the drag destination inside the effect's documented content view.
extension NSWindow {
    func installGlass(_ body:NSView,radius:CGFloat){
        isOpaque=false
        backgroundColor = .clear
        let rect=contentView?.bounds ?? body.bounds
        body.frame=rect
        body.autoresizingMask=[.width,.height]
        if #available(macOS 26.0, *){
            let glass=NSGlassEffectView(frame:rect)
            glass.style = .regular
            glass.cornerRadius=radius
            glass.contentView=body
            contentView=glass
        }else{
            let blur=NSVisualEffectView(frame:rect)
            blur.material = .popover
            blur.state = .active
            blur.blendingMode = .behindWindow
            blur.wantsLayer=true
            blur.layer?.cornerRadius=radius
            blur.layer?.masksToBounds=true
            blur.addSubview(body)
            contentView=blur
        }
    }
}

class Surface:NSView {
    var radius:CGFloat=14
    override func draw(_ dirtyRect:NSRect){
        let shape=NSBezierPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),xRadius:radius,yRadius:radius)
        NSColor.labelColor.withAlphaComponent(0.052).setFill();shape.fill()
        NSColor.white.withAlphaComponent(0.12).setStroke();shape.lineWidth=0.6;shape.stroke()
    }
}

final class OrbButton:NSButton {
    private var hover=false
    private var area:NSTrackingArea?
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let area{removeTrackingArea(area)}
        let a=NSTrackingArea(rect:bounds,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil)
        area=a;addTrackingArea(a)
    }
    override func mouseEntered(with event:NSEvent){hover=true;needsDisplay=true}
    override func mouseExited(with event:NSEvent){hover=false;needsDisplay=true}
    override func draw(_ rect:NSRect){
        let r=bounds.height/2
        let path=NSBezierPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),xRadius:r,yRadius:r)
        NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.21:(hover ? 0.145:0.075)).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.16).setStroke();path.lineWidth=0.6;path.stroke()
        super.draw(rect)
    }
}

func drawGlassRim(_ bounds:NSRect, radius:CGFloat){
    NSGraphicsContext.saveGraphicsState()
    defer{NSGraphicsContext.restoreGraphicsState()}
    let path=NSBezierPath(roundedRect:bounds.insetBy(dx:0.8,dy:0.8),xRadius:radius,yRadius:radius)
    path.append(NSBezierPath(roundedRect:bounds.insetBy(dx:1.7,dy:1.7),xRadius:radius-0.9,yRadius:radius-0.9))
    path.windingRule = .evenOdd
    path.addClip()
    let stops:[CGFloat]=[0.40,0.055,0.08,0.28]
    NSGradient(colors:stops.map{NSColor.white.withAlphaComponent($0)})?.draw(in:bounds,angle:65)
}
final class GlassBody:NSView {
    override func draw(_ dirtyRect:NSRect){drawGlassRim(bounds,radius:21)}
}
