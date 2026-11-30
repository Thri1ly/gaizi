// Compile with: cc drive_route_test.c -lm -o drive-route-test
#include "../src/MPDriveRoute.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    int routes=0;
    for(int display=0;display<3;display++) {
        MPDrivePoint low={-2200+display*1700,-90+display*60};
        MPDrivePoint high={low.x+850+250*display,low.y+490+180*display};
        for(int x=0;x<=10;x++) for(int y=0;y<=10;y++) {
            MPDrivePoint p={low.x+(high.x-low.x)*x/10.,low.y+(high.y-low.y)*y/10.};
            MPDriveRoute route=MPCircuit(p,low,high);
            MPDrivePoint entry=route.points[0];
            double nearest=fmin(fmin(p.x-low.x,high.x-p.x),fmin(p.y-low.y,high.y-p.y));
            assert(fabs(hypot(p.x-entry.x,p.y-entry.y)-nearest)<1e-7);
            double perimeter=0;
            for(int j=1;j<6;j++)
                perimeter+=hypot(route.points[j].x-route.points[j-1].x,route.points[j].y-route.points[j-1].y);
            assert(fabs(perimeter-2*(high.x-low.x+high.y-low.y))<1e-7);
            int n=0;
            while(!MPDriveAdvance(&route,&p,7.3)) {
                assert(++n<5000);
                assert(p.x>=low.x-1e-7 && p.x<=high.x+1e-7 && p.y>=low.y-1e-7 && p.y<=high.y+1e-7);
            }
            assert(p.x==entry.x && p.y==entry.y);
            routes++;
        }
    }
    printf("PASS %d edge-entry, complete-perimeter, bounds and exact-parking routes\n",routes);
    return 0;
}
