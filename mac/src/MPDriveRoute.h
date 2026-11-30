#ifndef MP_DRIVE_ROUTE_H
#define MP_DRIVE_ROUTE_H
#include <math.h>

// Screen coordinates in logical points. Increasing y moves toward the menu bar.
typedef struct { double x, y; } MPDrivePoint;
typedef struct {
    MPDrivePoint points[6];
    int count, next;
} MPDriveRoute;

static inline MPDriveRoute MPCircuit(MPDrivePoint current, MPDrivePoint low, MPDrivePoint high) {
    MPDrivePoint corners[4] = {{low.x,low.y},{low.x,high.y},{high.x,high.y},{high.x,low.y}};
    double distances[4] = {current.x-low.x,high.y-current.y,high.x-current.x,current.y-low.y};
    int side=0;
    for (int i=1;i<4;i++) if (distances[i]<distances[side]) side=i;
    MPDrivePoint entry=current;
    if (side==0 || side==2) entry.x=corners[side].x;
    else entry.y=corners[side].y;
    MPDriveRoute route={0};
    route.points[0]=entry;
    for(int i=1;i<=4;i++) route.points[i]=corners[(side+i)%4];
    route.points[5]=entry;
    route.count=6;
    return route;
}

// Apply a bounded travel distance. Consuming any remainder at corners keeps a
// complete lap frame-rate independent and lands exactly on the entry point.
static inline int MPDriveAdvance(MPDriveRoute *route, MPDrivePoint *position, double distance) {
    while(route->next<route->count) {
        MPDrivePoint target=route->points[route->next];
        double dx=target.x-position->x, dy=target.y-position->y, gap=hypot(dx,dy);
        if(gap>distance && gap>0) {
            position->x += dx*distance/gap;
            position->y += dy*distance/gap;
            return 0;
        }
        *position=target;
        distance-=gap;
        route->next++;
    }
    return 1;
}
#endif
