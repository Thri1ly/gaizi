#import "MPCatView.h"
#import <math.h>

static inline double MPWave(double t) { return sin(t*2*M_PI); }
static NSColor *MPColor(unsigned rgb) {
    return [NSColor colorWithSRGBRed:((rgb>>16)&255)/255. green:((rgb>>8)&255)/255.
        blue:(rgb&255)/255. alpha:1];
}
static void MPFill(CGContextRef c, unsigned rgb, CGFloat a) {
    CGContextSetRGBFillColor(c, ((rgb>>16)&255)/255., ((rgb>>8)&255)/255., (rgb&255)/255., a);
}
static void MPStroke(CGContextRef c, unsigned rgb, CGFloat width) {
    CGContextSetRGBStrokeColor(c, ((rgb>>16)&255)/255., ((rgb>>8)&255)/255., (rgb&255)/255.,1);
    CGContextSetLineWidth(c,width); CGContextSetLineJoin(c,kCGLineJoinRound); CGContextSetLineCap(c,kCGLineCapRound);
}
static void MPPolygon(CGContextRef c,const CGPoint *p,size_t n,unsigned fill,unsigned edge,CGFloat line) {
    CGContextBeginPath(c); CGContextAddLines(c,p,n); CGContextClosePath(c);
    MPFill(c,fill,1);
    if (line>0) { MPStroke(c,edge,line); CGContextDrawPath(c,kCGPathFillStroke); }
    else CGContextFillPath(c);
}
static void MPLine(CGContextRef c,const CGPoint *p,size_t n,unsigned color,CGFloat line) {
    CGContextBeginPath(c); CGContextAddLines(c,p,n); MPStroke(c,color,line); CGContextStrokePath(c);
}
static void MPOval(CGContextRef c,CGRect box,unsigned rgb,CGFloat alpha) {
    MPFill(c,rgb,alpha); CGContextFillEllipseInRect(c,box);
}
static void MPText(NSString *text,NSPoint p,CGFloat size,unsigned rgb,CGFloat alpha) {
    [text drawAtPoint:p withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:size weight:NSFontWeightMedium],
        NSForegroundColorAttributeName:[MPColor(rgb) colorWithAlphaComponent:alpha]}];
}
typedef struct { NSRect rect; NSPoint pivot; CGFloat degrees; BOOL mirror; } MPPortraitFrame;

@implementation MPCatView {
    NSDictionary<NSString *,NSImage *> *_art;
}
- (instancetype)initWithFrame:(NSRect)r {
    self=[super initWithFrame:r];
    if (!self) return nil;
    NSMutableDictionary *images=[NSMutableDictionary dictionary];
    NSURL *dir=[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"assets" isDirectory:YES];
    for (NSString *pose in @[@"sit",@"walk1",@"walk2",@"pounce",@"sleep",@"groom",@"eat",@"pet",@"carry",@"drive"]) {
        NSURL *url=[dir URLByAppendingPathComponent:[pose stringByAppendingPathExtension:@"png"]];
        NSImage *image=[[NSImage alloc] initWithContentsOfURL:url];
        if (image) images[pose]=image;
    }
    _art=[images copy]; _facesRight=YES; _size=160;
    return self;
}
- (BOOL)isOpaque { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)mouseDown:(NSEvent *)event { [self.input press:event]; }
- (void)mouseDragged:(NSEvent *)event { [self.input drag:event]; }
- (void)mouseUp:(NSEvent *)event { [self.input releasePress:event]; }
- (void)rightMouseDown:(NSEvent *)event { [self.input openMenu]; }

- (NSImage *)portrait:(MPPortraitFrame *)frame {
    if (_driving) {
        NSImage *car=_art[@"drive"];
        CGFloat width=MIN(NSWidth(self.bounds)-12,_size*1.58);
        CGFloat height=width*car.size.height/MAX(1.,car.size.width);
        CGFloat ground=_size*.08;
        BOOL moving=_motion==MPDriveCruise || _motion==MPDriveReverse;
        frame->rect=NSMakeRect(NSMidX(self.bounds)-width*.5,ground+(moving?.7*MPWave(_elapsed*2.4):0),width,height);
        frame->pivot=NSMakePoint(NSMidX(frame->rect),NSMinY(frame->rect));
        frame->degrees=0; frame->mirror=_facesRight;
        return car;
    }
    NSString *pose=@"sit";
    double h=1, lift=0, tilt=0, breath=.006*MPWave(_phase*.33);
    BOOL walk=_motion==MPWalk || _motion==MPChase || (_motion==MPYarn && _elapsed>.42 && _pounceAt<0);
    if (walk) {
        double rate=_motion==MPWalk ? 3.2 : 5.2;
        pose=((NSInteger)(_elapsed*rate*2)%2)==0 ? @"walk1" : @"walk2";
        h=.80; lift=.025*fabs(MPWave(_elapsed*rate));
    } else {
        switch (_motion) {
            case MPYarn:
                pose=@"pounce"; h=.73;
                if (_pounceAt>=0) lift=.13*sin(MIN(1.,(_elapsed-_pounceAt)/.46)*M_PI);
                break;
            case MPCarry: pose=@"carry"; tilt=4.5*MPWave(_elapsed*.7); lift=.045; break;
            case MPGroom: pose=@"groom"; h=.90; tilt=3*MPWave(_elapsed*1.3); break;
            case MPSleep: case MPDoze: pose=@"sleep"; h=.55; breath=.015*MPWave(_phase*.27); break;
            case MPEat: pose=@"eat"; h=.78; tilt=2.1*MPWave(_elapsed*2); break;
            case MPPet: pose=@"pet"; h=.97; tilt=2*MPWave(_elapsed*.8); break;
            case MPFocus: breath=.008*MPWave(_phase*.25); break;
            default: break;
        }
    }
    NSImage *img=_art[pose];
    CGFloat aspect=img ? img.size.width/MAX(1.,img.size.height) : 1.;
    CGFloat height=MIN(_size*h,_size*1.67/aspect), width=height*aspect*(1-breath*.32);
    height*=1+breath;
    CGFloat cx=NSMidX(self.bounds), base=_size*(.08+lift);
    frame->rect=NSMakeRect(cx-width*.5,base,width,height);
    frame->pivot=NSMakePoint(cx,base+height*.35);
    frame->degrees=tilt; frame->mirror=!_facesRight && (walk || [pose isEqualToString:@"pounce"]);
    return img;
}
- (CGFloat)cell { return MIN((NSWidth(self.bounds)-12)/3., _size*.62); }
- (CGFloat)boxLeft:(NSInteger)i { return NSMidX(self.bounds)+(i-1.5)*self.cell; }
- (double)peek {
    double cycle=fmod(_elapsed+1.8,3.5); return cycle<1. ? sin(cycle*M_PI) : 0.;
}
- (double)shake:(NSInteger)i {
    return (i==_wrongBox && _wrongAge>=0 && _wrongAge<.58) ?
        (1-_wrongAge/.58)*6*sin(_wrongAge*38) : 0;
}
- (NSInteger)boxAt:(NSPoint)p {
    CGFloat scale=self.cell/80, floorY=_size*.08;
    if (scale<=0) return -1;
    static NSBezierPath *hull;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        hull=[NSBezierPath bezierPath];
        const CGPoint corners[]={{4,30},{14,19},{74,21},{75,25},{73,60},{64,67},{8,65}};
        [hull moveToPoint:corners[0]];
        for (NSUInteger n=1;n<sizeof(corners)/sizeof(CGPoint);n++) [hull lineToPoint:corners[n]];
        [hull closePath];
    });
    for (NSInteger i=0;i<3;i++) {
        CGPoint q=CGPointMake((p.x-[self boxLeft:i])/scale,69-(p.y-floorY)/scale);
        double angle=-[self shake:i]*M_PI/180, u=q.x-40,v=q.y-65;
        q=CGPointMake(40+u*cos(angle)-v*sin(angle),65+u*sin(angle)+v*cos(angle));
        if ([hull containsPoint:q]) return i;
        if (i==_hiddenBox && self.peek>0 && q.y<24 && q.y>=24-14*self.peek && q.x>22 && q.x<56) return i;
        if (i==_wrongBox && _wrongAge>=0 && _wrongAge<1.05 &&
            hypot(q.x-41,q.y-(27-31*sin(_wrongAge/1.05*M_PI)))<=9) return i;
    }
    return -1;
}
- (BOOL)hasContentAt:(NSPoint)p {
    if (_motion==MPBoxes) return [self boxAt:p]>=0;
    MPPortraitFrame frame;
    NSImage *image=[self portrait:&frame];
    if (!image) return NO;
    double a=-frame.degrees*M_PI/180, x=p.x-frame.pivot.x,y=p.y-frame.pivot.y;
    NSPoint q=NSMakePoint(frame.pivot.x+x*cos(a)-y*sin(a), frame.pivot.y+x*sin(a)+y*cos(a));
    if (frame.mirror) q.x=2*NSMidX(frame.rect)-q.x;
    if (!NSPointInRect(q,frame.rect)) return NO;
    return [image hitTestRect:NSMakeRect(q.x-.25,q.y-.25,.5,.5) withImageDestinationRect:frame.rect
        context:nil hints:nil flipped:NO];
}
- (void)drawBubble:(CGFloat)bottom {
    if (!_bubble.length) return;
    NSFont *font=[NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium];
    NSMutableParagraphStyle *style=[[NSMutableParagraphStyle alloc] init];
    style.lineBreakMode=NSLineBreakByTruncatingTail;
    NSDictionary *attrs=@{NSFontAttributeName:font,NSForegroundColorAttributeName:MPColor(0x303D39),
        NSParagraphStyleAttributeName:style};
    CGFloat width=MIN(NSWidth(self.bounds)-12,ceil([_bubble sizeWithAttributes:attrs].width)+20);
    CGFloat cx=NSMidX(self.bounds);
    NSRect r=NSMakeRect(cx-width*.5,MIN(bottom,NSHeight(self.bounds)-31),width,27);
    NSBezierPath *pill=[NSBezierPath bezierPathWithRoundedRect:r xRadius:12 yRadius:12];
    [MPColor(0xFCFAEF) setFill]; [pill fill]; [MPColor(0x9DAAA1) setStroke]; pill.lineWidth=1; [pill stroke];
    NSBezierPath *dot=[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(cx-12,r.origin.y-6,4,4)];
    [MPColor(0xFCFAEF) setFill]; [dot fill]; [MPColor(0x9DAAA1) setStroke]; [dot stroke];
    [_bubble drawInRect:NSInsetRect(r,10,5) withAttributes:attrs];
}
- (void)drawHearts:(CGContextRef)c at:(NSPoint)p {
    for (NSInteger i=0;i<3;i++) {
        double t=fmod(_elapsed*.68+i/3.,1.),sz=.52+t*.45;
        CGContextSaveGState(c); CGContextTranslateCTM(c,p.x+sin(t*5+i)*10+i*5,p.y+t*28);
        CGContextScaleCTM(c,sz,sz); MPFill(c,0xE88382,sin(t*M_PI)*.94);
        CGContextBeginPath(c); CGContextMoveToPoint(c,0,-8);
        CGContextAddCurveToPoint(c,-17,3,-5,13,0,5); CGContextAddCurveToPoint(c,5,13,17,3,0,-8);
        CGContextFillPath(c); CGContextRestoreGState(c);
    }
}
- (void)drawMeal:(CGContextRef)c at:(NSPoint)p {
    CGFloat s=_size/160;
    CGContextSaveGState(c); CGContextTranslateCTM(c,p.x,p.y); CGContextScaleCTM(c,s,s);
    MPPolygon(c,(CGPoint[]){{-18,5},{18,5},{15,-4},{10,-7},{-11,-7},{-16,-3}},6,0x8BB8A5,0x303D39,1.2);
    MPOval(c,CGRectMake(-18,2,36,6.7),0xFFF3CE,1);
    double k=MAX(.25,1-_elapsed/5.);
    CGContextTranslateCTM(c,0,8+1.4*MPWave(_elapsed)); CGContextScaleCTM(c,k,k);
    CGContextBeginPath(c); CGContextMoveToPoint(c,-13,0); CGContextAddQuadCurveToPoint(c,-4,10,8,2);
    CGContextAddLineToPoint(c,15,7); CGContextAddLineToPoint(c,14,-7); CGContextAddLineToPoint(c,8,-3);
    CGContextAddQuadCurveToPoint(c,-4,-10,-13,0); CGContextClosePath(c); MPFill(c,0xEEAA78,1);
    MPStroke(c,0x303D39,1.2); CGContextDrawPath(c,kCGPathFillStroke);
    MPOval(c,CGRectMake(-8,0,2,2),0x303D39,1); CGContextRestoreGState(c);
}
// Coordinates follow the actual 1024 × 510 source art, with y measured from the ground.
- (void)drawCarDetails:(CGContextRef)c rect:(NSRect)r image:(NSImage *)image {
    double w=NSWidth(r),h=NSHeight(r);
    if (_motion==MPDriveCruise || _motion==MPDriveReverse) {
        for (NSInteger i=0;i<2;i++) {
            double cx=NSMinX(r)+w*(i==0?.182:.797), cy=NSMinY(r)+h*.178;
            double rx=w*(i==0?.060:.064), ry=h*.128;
            CGContextSaveGState(c);
            CGContextAddEllipseInRect(c,CGRectMake(cx-rx,cy-ry,rx*2,ry*2)); CGContextClip(c);
            CGContextTranslateCTM(c,cx,cy); CGContextScaleCTM(c,rx,ry);
            CGContextRotateCTM(c,_wheelAngle);
            CGContextScaleCTM(c,1/rx,1/ry); CGContextTranslateCTM(c,-cx,-cy);
            [image drawInRect:r fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:NO hints:nil];
            CGContextRestoreGState(c);
        }
    }
    if (_reversing) {
        CGPoint tail[]={{NSMinX(r)+.913*w,NSMinY(r)+.45*h},{NSMinX(r)+.961*w,NSMinY(r)+.464*h},
                        {NSMinX(r)+.982*w,NSMinY(r)+.478*h}};
        MPLine(c,tail,3,0xFC5F50,MAX(2.,w*.019));
        MPLine(c,tail,3,0xFFEBD9,MAX(1.,w*.006));
    }
    if (!_headlights) return;
    CGPoint led[]={{.022,.372},{.045,.391},{.089,.407},{.109,.412}};
    CGContextSaveGState(c); CGContextTranslateCTM(c,r.origin.x,r.origin.y); CGContextScaleCTM(c,w,h);
    CGContextSetAlpha(c,.53);
    MPPolygon(c,(CGPoint[]){{.073,.394},{-.053,.46},{-.053,.305},{.025,.372}},4,0xF7D984,0,0);
    CGContextRestoreGState(c);
    for (int i=0;i<4;i++) { led[i].x=NSMinX(r)+led[i].x*w; led[i].y=NSMinY(r)+led[i].y*h; }
    MPLine(c,led,4,0xFFE197,MAX(2.,w*.021));
    MPLine(c,led,4,0xFFFFEF,MAX(1.,w*.009));
}
- (void)drawPortrait:(CGContextRef)c {
    MPPortraitFrame f; NSImage *img=[self portrait:&f]; if (!img) return;
    CGFloat cx=NSMidX(self.bounds), floorY=_size*.08, h=NSHeight(f.rect), w=NSWidth(f.rect);
    CGFloat shadowW=MIN(w*.7,_size*.92);
    MPOval(c,CGRectMake(cx-shadowW*.5,floorY-_size*.025,shadowW,_size*.05),0x3F4541,.15);
    CGContextSaveGState(c); CGContextTranslateCTM(c,f.pivot.x,f.pivot.y); CGContextRotateCTM(c,f.degrees*M_PI/180);
    CGContextScaleCTM(c,f.mirror?-1:1,1); CGContextTranslateCTM(c,-f.pivot.x,-f.pivot.y);
    [img drawInRect:f.rect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
        fraction:1 respectFlipped:NO hints:nil];
    if (_driving) [self drawCarDetails:c rect:f.rect image:img];
    CGContextRestoreGState(c);
    if (_motion==MPPet) [self drawHearts:c at:NSMakePoint(cx+w*.24,NSMinY(f.rect)+h*.82)];
    if (_motion==MPEat) [self drawMeal:c at:NSMakePoint(cx+MIN(w*.35,_size*.46),floorY+2)];
    if (_motion==MPSleep || _motion==MPDoze) {
        for (NSInteger i=0;i<2;i++) {
            double t=fmod(_elapsed*.34+i*.5,1.);
            MPText(@"z",NSMakePoint(cx+w*.25+12*t,NSMinY(f.rect)+h*.82+t*19),i==0?12:18,0x303D39,sin(t*M_PI)*.85);
        }
    }
    [self drawBubble:NSMaxY(f.rect)+11];
}
- (void)drawBox:(NSInteger)i context:(CGContextRef)c {
    double scale=self.cell/80.;
    CGContextSaveGState(c);
    CGContextTranslateCTM(c,[self boxLeft:i],_size*.08+69*scale); CGContextScaleCTM(c,scale,-scale);
    MPOval(c,CGRectMake(8,65,64,6),0x41443D,.16);
    CGContextTranslateCTM(c,40,65); CGContextRotateCTM(c,[self shake:i]*M_PI/180); CGContextTranslateCTM(c,-40,-65);
    const unsigned brown=0x61483F;
    MPPolygon(c,(CGPoint[]){{4,29},{15,21},{74,23},{63,32}},4,brown,brown,1.8);
    if (i==_hiddenBox && self.peek>0) {
        NSImage *cat=_art[@"sit"]; CGFloat h=34*cat.size.height/MAX(1.,cat.size.width);
        CGContextSaveGState(c); CGContextClipToRect(c,CGRectMake(18,0,45,24));
        // The surrounding cardboard is drawn in downward local coordinates. Undo that flip for the PNG.
        CGContextTranslateCTM(c,22,24-14*self.peek+h); CGContextScaleCTM(c,1,-1);
        [cat drawInRect:NSMakeRect(0,0,34,h) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
            fraction:1 respectFlipped:NO hints:nil];
        CGContextRestoreGState(c);
    }
    if (i==_wrongBox && _wrongAge>=0 && _wrongAge<1.05) {
        double jump=sin(_wrongAge/1.05*M_PI);
        CGContextSaveGState(c); CGContextTranslateCTM(c,41,27-31*jump); CGContextRotateCTM(c,.61*jump);
        MPPolygon(c,(CGPoint[]){{-8,-1},{-6,-7},{2,-9},{8,-5},{10,2},{5,8},{-1,9},{-8,5}},
            8,0xF6F0D9,brown,1.8);
        MPLine(c,(CGPoint[]){{-6,-4},{-2,0},{1,-5}},3,0xBC8359,1.2);
        MPLine(c,(CGPoint[]){{-2,0},{4,2},{2,7}},3,0xBC8359,1.2);
        CGContextRestoreGState(c);
    }
    MPPolygon(c,(CGPoint[]){{5,30},{65,32},{64,67},{8,65}},4,0xDAA36E,brown,1.8);
    MPPolygon(c,(CGPoint[]){{65,32},{75,25},{73,60},{64,67}},4,0xBC8359,brown,1.8);
    MPPolygon(c,(CGPoint[]){{4,30},{14,19},{38,21},{31,31}},4,0xF4C795,brown,1.8);
    MPPolygon(c,(CGPoint[]){{46,31},{53,21},{75,23},{65,32}},4,0xF4C795,brown,1.8);
    MPPolygon(c,(CGPoint[]){{15,31},{22,31},{22,43},{19,41},{15,43}},5,0xF4DBC0,0,0);
    const unsigned stamp=0x496D61;
    if (i==0) {
        MPLine(c,(CGPoint[]){{28,56},{36,48},{42,43}},3,stamp,1.8);
        MPPolygon(c,(CGPoint[]){{32,52},{27,50},{28,45},{33,48}},4,0xD4B080,stamp,1.6);
        MPPolygon(c,(CGPoint[]){{36,49},{39,43},{44,42},{42,47}},4,0xD4B080,stamp,1.6);
    } else if (i==1) {
        MPPolygon(c,(CGPoint[]){{25,51},{30,47},{36,47},{40,49},{46,46},{45,55},{40,52},{34,55},{29,54}},
            9,0xD4B080,stamp,1.6);
        MPOval(c,CGRectMake(29.7,49.2,2,2),stamp,1);
    } else {
        MPPolygon(c,(CGPoint[]){{36,42},{38,47},{44,47},{40,51},{41,57},{36,54},{30,57},{31,51},{27,47},{33,47}},
            10,0xD4B080,stamp,1.6);
    }
    MPLine(c,(CGPoint[]){{51,58},{58,58}},2,0xBC8359,1.2);
    MPLine(c,(CGPoint[]){{51,61},{56,61}},2,0xBC8359,1.2);
    CGContextRestoreGState(c);
}
- (void)drawRect:(NSRect)dirty {
    CGContextRef c=NSGraphicsContext.currentContext.CGContext;
    CGContextClearRect(c,dirty);
    CGContextSetInterpolationQuality(c,kCGInterpolationHigh);
    if (_motion==MPBoxes) {
        for (NSInteger i=0;i<3;i++) [self drawBox:i context:c];
        [self drawBubble:_size*.08+self.cell+8];
    } else [self drawPortrait:c];
}
@end

@implementation MPYarnView
- (BOOL)isOpaque { return NO; }
- (void)drawRect:(NSRect)dirty {
    CGContextRef c=NSGraphicsContext.currentContext.CGContext;
    CGContextClearRect(c,dirty);
    CGContextSaveGState(c); CGContextScaleCTM(c,NSWidth(self.bounds)/32,NSHeight(self.bounds)/32);
    CGContextTranslateCTM(c,16,16); CGContextRotateCTM(c,_angle*M_PI/180); CGContextTranslateCTM(c,-16,-16);
    MPOval(c,CGRectMake(4.4,4.4,23.2,23.2),0xEA9475,1);
    MPStroke(c,0x764D48,1.5); CGContextStrokeEllipseInRect(c,CGRectMake(4.4,4.4,23.2,23.2));
    const CGPoint strokes[][3]={{{7,20},{14,20},{25,11}},{{6,17},{13,17},{23,8}},
        {{8,12},{13,12},{18,6}},{{9,24},{17,25},{26,16}},{{12,24},{18,24},{23,20}},
        {{7,15},{15,14},{21,8}}};
    for (NSUInteger i=0;i<6;i++) {
        CGContextBeginPath(c); CGContextMoveToPoint(c,strokes[i][0].x,strokes[i][0].y);
        CGContextAddQuadCurveToPoint(c,strokes[i][1].x,strokes[i][1].y,strokes[i][2].x,strokes[i][2].y);
        MPStroke(c,i>=4?0xFFD5AB:0xB86553,1.25); CGContextStrokePath(c);
    }
    CGContextRestoreGState(c);
}
@end


@implementation MPParkingView
- (BOOL)isOpaque { return NO; }
- (void)drawRect:(NSRect)dirty {
    CGContextRef c=NSGraphicsContext.currentContext.CGContext;
    CGContextClearRect(c,dirty);
    NSRect box=NSInsetRect(self.bounds,2,2);
    NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:box xRadius:4 yRadius:4];
    [[MPColor(0x254E4C) colorWithAlphaComponent:.68] setFill]; [path fill];
    CGFloat dash[]={7,4}; [path setLineDash:dash count:2 phase:0];
    [MPColor(0xD7E8CA) setStroke]; path.lineWidth=1.8; [path stroke];
    MPText(@"P",NSMakePoint(NSMinX(box)+7,NSMidY(box)-8),12,0xFFFFFF,1);
}
@end
