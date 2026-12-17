int shake(double x,double y,double time);
void resetMotion(void);
int bindShortcut(int slot,unsigned code,unsigned modifiers);
void clearShortcuts(void);
void historyCapacity(long maximum);
void expireHistory(long seconds);
#include <CoreFoundation/CoreFoundation.h>
void historyPush(CFTypeRef data,long size);
long historyCount(void);
CFTypeRef historyGet(long index) CF_RETURNS_NOT_RETAINED;
void historyRemove(long index);
void historyClear(void);
void watchClipboard(int enabled);
void historyLimit(long mib);
