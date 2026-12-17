#include <Carbon/Carbon.h>
#include "Input.h"
#include <math.h>
// Time a continuous sequence of deliberate reversals, not the drag itself.
static double start,lastTurn,lastMotion,px,py;
static int axis,dir,turns,tracking;
void resetMotion(void){tracking=axis=dir=turns=0;}
int shake(double x,double y,double t){
 if(!tracking || t<lastTurn || t-lastTurn>0.34){
  resetMotion();tracking=1;start=lastMotion=lastTurn=t;px=x;py=y;return 0;
 }
 double dx=x-px,dy=y-py;
 if(!axis){
  if(fmax(fabs(dx),fabs(dy))<10){
   if(fmax(fabs(dx),fabs(dy))<3)start=t;
   return 0;
  }
  axis=fabs(dx)>fabs(dy)?1:2;
  dir=(axis==1?dx:dy)>0?1:-1;
  lastTurn=t;
 }
 double d=axis==1?dx:dy;
 if(d*dir<=-12){
  dir=-dir;turns++;lastTurn=t;
 }
 if(d*dir>=1)lastMotion=t;
 if(turns>=2 && t>=start+0.32 && t-lastTurn<=0.18 && t-lastMotion<0.10){resetMotion();return 1;}
 if(d*dir>0){px=x;py=y;}
 return 0;
}
extern void openShelf(int);
static OSStatus key(EventHandlerCallRef h,EventRef event,void *p){
 EventHotKeyID id;
 if(GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,NULL,sizeof(id),NULL,&id)||id.signature!='DnSt')return eventNotHandledErr;
 openShelf(id.id);return noErr;
}
static EventHotKeyRef refs[3];
static int installed;
void clearShortcuts(void){
 for(int i=0;i<3;i++)if(refs[i]){UnregisterEventHotKey(refs[i]);refs[i]=NULL;}
}
int bindShortcut(int slot,unsigned code,unsigned modifiers){
 if(slot<0||slot>=3||refs[slot])return 0;
 if(!installed){
  EventTypeSpec spec={kEventClassKeyboard,kEventHotKeyPressed};
  if(InstallApplicationEventHandler(key,1,&spec,NULL,NULL))return 0;
  installed=1;
 }
 EventHotKeyID id={'DnSt',slot+1};
 return RegisterEventHotKey(code,modifiers,id,GetApplicationEventTarget(),0,&refs[slot])==noErr;
}
// Keep immutable clip objects, newest first, bounded by bytes and count.
#include <dispatch/dispatch.h>
static long LIMIT=8L*1024*1024;
#include <time.h>
#include <malloc/malloc.h>
static struct record {CFTypeRef data;long cost;time_t created;} list[200];
static long capacity=100;
static long count,bytes;
long historyCount(void){return count;}
CFTypeRef historyGet(long i){return i>=0 && i<count?list[i].data:NULL;}
void historyRemove(long i){
 if(i<0||i>=count)return;
 bytes-=list[i].cost;
 CFRelease(list[i].data);
 --count;
 memmove(list+i,list+i+1,(count-i)*sizeof(*list));
}
void historyCapacity(long maximum){
 if(maximum<1||maximum>200)return;
 capacity=maximum;
 while(count>capacity)historyRemove(count-1);
}
void expireHistory(long seconds){
 if(seconds<=0)return;
 time_t now=time(NULL);
 while(count && now-list[count-1].created>=seconds)historyRemove(count-1);
}
void historyClear(void){
 long previous=bytes;
 while(count)historyRemove(count-1);
 if(previous>=1024*1024)malloc_zone_pressure_relief(NULL,0);
}
void historyLimit(long mib){
 if(mib<1||mib>32)return;
 LIMIT=mib*1024*1024;
 while(bytes>LIMIT)historyRemove(count-1);
}
void historyPush(CFTypeRef data,long size){
 if(!data || size<0 || size>LIMIT)return;
 CFRetain(data);
 for(long i=0;i<count;i++)if(size==list[i].cost && CFEqual(data,list[i].data)){historyRemove(i);break;}
 while(count>=capacity||bytes+size>LIMIT)historyRemove(count-1);
 memmove(list+1,list,count*sizeof(*list));
 list[0]=(struct record){data,size,time(NULL)};bytes+=size;count++;
}
extern void pollClipboard(void);
static dispatch_source_t timer;
static void tick(void *ctx){pollClipboard();}
void watchClipboard(int enabled){
 if(timer){dispatch_source_cancel(timer);dispatch_release(timer);timer=NULL;}
 if(!enabled)return;
 timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
 dispatch_source_set_timer(timer,dispatch_time(DISPATCH_TIME_NOW,400000000),400000000,80000000);
 dispatch_source_set_event_handler_f(timer,tick);
 dispatch_resume(timer);
}
