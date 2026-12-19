import AppKit

// A local vector scene doubles as the practice image. Coordinates are top-down.
enum Coast {
    static func image() -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let c = CGContext(data: nil, width: 2400, height: 1350, bitsPerComponent: 8, bytesPerRow: 0,
                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: 1350)
        c.scaleBy(x: 2, y: -2)
        var seed: UInt64 = 7247
        func random() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1
            return CGFloat(seed >> 32) / CGFloat(UInt32.max)
        }
        func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor { NSColor(rgb: rgb, alpha: alpha).cgColor }
        func gradient(_ colors: [Int], _ y0: CGFloat, _ y1: CGFloat) {
            let ramp = CGGradient(colorsSpace: space, colors: colors.map { color($0) } as CFArray, locations: nil)!
            c.drawLinearGradient(ramp, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [])
        }
        func poly(_ points: [(CGFloat, CGFloat)], _ rgb: Int, _ alpha: CGFloat = 1) {
            c.beginPath()
            c.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            c.closePath()
            c.setFillColor(color(rgb, alpha))
            c.fillPath()
        }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rgb: Int, _ alpha: CGFloat = 1) {
            c.setFillColor(color(rgb, alpha))
            c.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        func pine(_ x: CGFloat, _ y: CGFloat, _ h: CGFloat, _ rgb: Int) {
            let top = y - h
            rect(x - h * 0.012, top + 0.1 * h, h * 0.024, h, rgb)
            for i in 0..<12 {
                let f = CGFloat(i) / 12
                let ty = top + f * h * 0.78
                let w = h * (0.025 + 0.15 * f) * (0.7 + random() * 0.4)
                poly([(x,ty),(x-w,ty+h*0.19),(x,ty+h*0.16),(x+w,ty+h*0.20)], rgb)
            }
        }
        gradient([0x4389AD, 0x92CDC8, 0xFFD1A0, 0xFF896B], 0, 415)
        let sun = CGPoint(x: 784, y: 294)
        let glow = CGGradient(colorsSpace: space, colors: [color(0xFFF8AD,0.85),color(0xFFD780,0)] as CFArray, locations: nil)!
        c.drawRadialGradient(glow, startCenter: sun, startRadius: 36, endCenter: sun, endRadius: 235, options: [])
        c.setFillColor(color(0xFFFADE))
        c.fillEllipse(in: CGRect(x: sun.x-64, y: sun.y-64, width: 128, height: 128))
        for i in 0..<34 {
            let x = random() * 1300 - 120, y = 105 + random() * 238
            let w = 30 + random() * 210
            let h = 2 + random() * 6
            poly([(x,y),(x+w*0.55,y-h),(x+w*0.7,y-h*0.7),(x+w,y),(x+w*0.6,y+2)], i % 3 == 1 ? 0xFFDFB8 : 0xFFF4D2,0.36)
        }
        poly([(0,281),(104,238),(270,311),(335,331),(412,298),(525,356),(572,344),(655,382),(692,369),
              (753,398),(845,356),(869,358),(977,301),(1028,315),(1190,240),(1210,247),(1210,420),(0,420)],0xC88585,0.75)
        poly([(0,318),(158,294),(345,387),(442,348),(525,366),(612,406),(0,420)],0x937081)
        poly([(1200,264),(1152,289),(1097,301),(952,373),(915,366),(856,397),(791,413),(1200,415)],0x8F7188)
        gradient([0xFFC089,0xD78674,0x615D80,0x23415F], 410, 675)
        for _ in 0..<620 {
            let y = 409 + random() * 265
            let x = random() * 1200
            rect(x, y, 4 + random() * 70, random() * 2.5, random() > 0.5 ? 0xF8C78C : 0x514667, random() * 0.35)
        }
        for _ in 0..<175 {
            let y = 410 + random() * 214
            let w = random() * 62
            let x = sun.x - w/2 + (random() - 0.5) * (35 + (y - 410)*0.85)
            rect(x,y,w,0.5+random()*3,0xFFF4B3,0.88 - (y-410) / 320)
        }
        poly([(1200,305),(1132,323),(1084,367),(1022,385),(976,423),(942,435),(1200,438)],0x3F526B)
        poly([(1200,382),(1120,391),(1082,409),(1026,444),(986,461),(917,467),(877,481),(1200,486)],0x27435A)
        for _ in 0..<70 {
            let x = 974 + random() * 242
            pine(x, 477 - (x-974)*0.4, random() * (x-925)*0.25,0x27435A)
        }
        poly([(0,211),(120,251),(198,303),(274,389),(354,432),(463,445),(514,474),(0,476)],0x415471)
        for _ in 0..<95 {
            let x = random() * 305
            pine(x, 270 + x * 0.63, (318-x)*0.32*random()+9,0x415471)
        }
        // Lantern, tapered masonry, gallery and keeper's cottage.
        let navy = 0x202D47
        poly([(376,417),(392,244),(424,244),(441,417)],0xF7B784)
        poly([(376,417),(392,244),(412,244),(407,417)],0xAE5660)
        poly([(405,417),(413,244),(424,244),(441,417)],0xFFEDB9)
        poly([(386,306),(388,285),(428,285),(431,306)],0xC64343)
        poly([(381,357),(383,334),(434,334),(436,357)],0xC64343)
        for y in [266,318,374] { rect(398,CGFloat(y),5,10,navy) }
        rect(389,207,38,39,navy)
        rect(394,215,28,19,0xFFEC93)
        rect(407,215,2,19,navy)
        poly([(381,210),(408,191),(435,210)],navy)
        rect(407,182,2,16,navy)
        rect(380,241,56,6,navy)
        rect(380,232,56,2,navy)
        for x in stride(from: 380, through: 435, by: 5) { rect(CGFloat(x),232,1,10,navy) }
        poly([(422,420),(422,384),(439,365),(457,384),(457,425)],0xFDC087)
        rect(457,383,48,45,0x995061)
        poly([(417,385),(438,361),(487,361),(509,385),(456,385),(438,369),(424,385)],navy)
        rect(436,393,8,17,navy)
        for x in [464,479,493] { rect(CGFloat(x),391,5,8,0xFFCA77) }
        poly([(0,345),(135,356),(280,412),(326,401),(357,408),(404,399),(441,410),(505,407),
              (547,438),(576,449),(617,497),(672,511),(0,534)],0x233853)
        poly([(392,400),(424,409),(506,407),(548,438),(579,449),(619,497),(663,509),(583,490),
              (558,473),(520,462),(498,432),(464,432)],0xA25158)
        poly([(542,445),(575,453),(618,498),(576,481)],0xD8755B)
        for _ in 0..<125 {
            let x = random()*347
            pine(x,427 + random()*54,(365-x)*0.46*random()+35,0x233853)
        }
        poly([(0,384),(280,447),(311,481),(447,515),(544,526),(620,568),(660,615),(739,675),(0,675)],0x11273C)
        for _ in 0..<130 {
            let x = random()*550
            pine(x, 446 + 0.23*x, random()*(570-x)*0.49+27,0x11273C)
        }
        poly([(723,675),(865,599),(923,594),(1002,545),(1130,534),(1200,519),(1200,675)],0x11273C)
        for _ in 0..<115 {
            let x = 837 + random()*380
            pine(x, 649 - (x-837)*0.33, random()*(x-812)*0.59+17,0x11273C)
        }
        for (x,y,s): (CGFloat,CGFloat,CGFloat) in [(567,214,1.1),(611,190,0.8),(629,220,0.56),(894,160,0.74),(916,149,0.45)] {
            poly([(x-17*s,y-6*s),(x-6*s,y-4*s),(x,y),(x+9*s,y-7*s),(x+19*s,y-8*s),(x+8*s,y-4*s),(x,y+4*s)],navy)
        }
        return c.makeImage()!
    }
}
