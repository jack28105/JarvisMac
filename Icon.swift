import AppKit
let image=NSImage(size:NSSize(width:1024,height:1024))
image.lockFocus()
let shape=NSBezierPath(roundedRect:NSRect(x:91,y:91,width:842,height:842),xRadius:190,yRadius:190)
func color(_ n:Int)->NSColor {NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)}
NSGradient(colors:[color(0x042039),color(0x064e58),color(0x0cad98)])!.draw(in:shape,angle:62)
color(0x89fce1).withAlphaComponent(0.35).setStroke();shape.lineWidth=5;shape.stroke()
func bar(_ x:CGFloat,_ a:CGFloat,_ b:CGFloat,_ c:Int){
let p=NSBezierPath();p.move(to:.init(x:x,y:a));p.line(to:.init(x:x,y:b));p.lineWidth=54;p.lineCapStyle = .round;color(c).setStroke();p.stroke()
}
bar(232,494,544,0x77efda)
bar(321,475,593,0xbcfff2)
bar(413,439,661,0xffffff)
bar(506,505,612,0xffffff)
bar(716,464,666,0xb6fff1)
bar(802,526,588,0x70efdb)
let j=NSBezierPath()
j.move(to:.init(x:610,y:758));j.line(to:.init(x:610,y:427));j.curve(to:.init(x:460,y:266),controlPoint1:.init(x:610,y:328),controlPoint2:.init(x:547,y:266));j.curve(to:.init(x:313,y:359),controlPoint1:.init(x:392,y:266),controlPoint2:.init(x:340,y:303))
j.lineWidth=82;j.lineCapStyle = .round;NSColor.white.setStroke();j.stroke()
image.unlockFocus()
for size in [16,32,128,256,512] {
for scale in [1,2] {
let n=size*scale
let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
NSGraphicsContext.current!.imageInterpolation = .high
image.draw(in:NSRect(x:0,y:0,width:n,height:n))
NSGraphicsContext.restoreGraphicsState()
let file="build/Jarvis.iconset/icon_\(size)x\(size)"+(scale==2 ? "@2x":"")+".png"
try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
}}
