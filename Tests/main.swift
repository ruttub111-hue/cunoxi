import Foundation

func expect(_ predicate: @autoclosure ()->Bool,_ name:String) {
    if !predicate() { fatalError("FAIL: "+name) }
}
func near(_ a:Double,_ b:Double)->Bool { abs(a-b)<0.0001 }

let centered=StudioMath.place(imageWidth:400,imageHeight:300,width:100,height:140,pose:PhotoPose())
expect(near(centered.width,186.6666667) && near(centered.height,140),"covers portrait")
let turned=StudioMath.place(imageWidth:400,imageHeight:300,width:100,height:140,pose:PhotoPose(turns:1))
expect(near(turned.width,140) && near(turned.height,105),"covers rotated photo")
let moved=StudioMath.place(imageWidth:100,imageHeight:100,width:100,height:100,pose:PhotoPose(zoom:2,x:42,y:-40))
expect(near(moved.x,50) && near(moved.y,-50),"bounds prevent blank edges")
let stretch=StudioMath.place(imageWidth:200,imageHeight:100,width:100,height:140,pose:PhotoPose(turns:3,stretch:true))
expect(near(stretch.width,140) && near(stretch.height,100),"stretched rotated bounds")
expect(PhotoPose(turns:-1).turns == 3 && PhotoPose(turns:3).rotated.turns == 0,"quarter-turn normalization")
expect(StudioMath.pixels(width:"1170",height:"2532")?.0 == 1170,"phone export")
expect(StudioMath.pixels(width:"4096",height:"4096") == nil,"pixel budget")
expect(StudioMath.pixels(width:"a",height:"800") == nil,"invalid input")
print("PASS: 8 geometry/export tests")

