int shake(double x,double y,double time);
void resetMotion(void);
int bindShortcut(int slot,unsigned code,unsigned modifiers);
void clearShortcuts(void);
void historyCapacity(long maximum);
void expireHistory(long seconds);
#include <CoreFoundation/CoreFoundation.h>
void historyPush(CFDataRef data,long size);
long historyCount(void);
CFDataRef historyGet(long index);
void historyRemove(long index);
void historyClear(void);
void watchClipboard(int enabled);
void historyLimit(long mib);
