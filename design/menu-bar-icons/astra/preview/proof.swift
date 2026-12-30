import AppKit
let fixtures = Array(([("0","../now/0","Attuale"), ("G1","../gemini/1","Profilo"), ("G2","../gemini/2","Tre quarti"), ("A1","1","Battente"), ("A2","2","Alzata"), ("A3","3","Incasso"), ("A4","4","Doppio piano")].filter { FileManager.default.fileExists(atPath:$0.1+"-open.svg") }).prefix(CommandLine.arguments.contains("--originals") ? 3 : 7))
func gray(_ value:CGFloat) -> NSColor { .init(white:value,alpha:1) }
func bitmap(_ w:Int,_ h:Int,_ draw:()->Void)->NSBitmapImageRep {
 let b = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:b)!
 draw()
 NSGraphicsContext.restoreGraphicsState()
 return b
}
func save(_ b:NSBitmapImageRep, _ file:String) {try! b.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"preview/"+file+".png"))}
func label(_ str:String,_ x:Int,_ y:Int,_ size:Int,_ tone:CGFloat,_ bold:Bool=false,_ numeric:Bool=false) {
 let font = numeric ? NSFont.monospacedDigitSystemFont(ofSize:CGFloat(size),weight:.regular) : NSFont.systemFont(ofSize:CGFloat(size),weight:bold ? .semibold : .regular)
 let attr:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:gray(tone)]
 let s = str as NSString
 s.draw(at:NSPoint(x:CGFloat(x),y:round(CGFloat(y)-s.size(withAttributes:attr).height/2)),withAttributes:attr)
}
func rect(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ tone:CGFloat) {
 gray(tone).setFill(); NSRect(x:x,y:y,width:w,height:h).fill()
}
let H=78+fixtures.count*96
let proof=bitmap(775,H){
 rect(0,0,775,H,1)
 label("Coffinate",20,H-28,18,0.08,true)
 for (x,caption) in [(165,"18 px   /   1×"),(395,"36 px   /   2×")] {
  label(caption,x,H-25,14,0.15,true)
  label("Aperta",x==165 ? 177:452,H-49,11,0.39); label("Chiusa",x==165 ? 274:646,H-49,11,0.39)
 }
 for (i,(id,path,name)) in fixtures.enumerated(){
  let mid=H-105-i*96
  label(id,20,mid+10,15,0.1,true); label(name,20,mid-10,13,0.4)
  for s in [1,2]{
   let x=s==1 ? 145 : 370, w=s==1 ? 208 : 384
   for dark in [false,true]{
    let y=mid+(dark ? -21:21)
    rect(x,y-21,w,42,dark ? 0.125:0.925)
    for open in [true,false]{
     let state=open ? "open":"closed"
     let svg=NSImage(contentsOfFile:path+"-"+state+".svg")!
     let iw=Int(svg.size.width)*s,ih=18*s
     let r=NSRect(x:0,y:0,width:iw,height:ih)
     let glyph=bitmap(iw,ih){
      svg.draw(in:r)
      if dark {NSColor.white.setFill();r.fill(using:.sourceIn)}
     }
     let cx=x+(open ? (dark ? 30:50):147)*s
     glyph.draw(in:NSRect(x:cx-iw/2,y:y-ih/2,width:iw,height:ih),from:r,operation:.sourceOver,fraction:1,respectFlipped:false,hints:nil)
     if dark && open {label("1:59",cx+iw/2+4*s,y,13*s,1,false,true)}
    }
   }
  }
  if i==2 {rect(20,mid-48,734,1,0.8)}
 }
}
save(proof,fixtures.count>3 ? "confronto":"finalisti")
