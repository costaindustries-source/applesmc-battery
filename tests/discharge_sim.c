// SPDX-License-Identifier: GPL-2.0
// User-space test of the "forced discharge" block extracted from the driver.
#include <stdio.h>
#include <stdbool.h>
#include <string.h>
#include <stdlib.h>
#include <sys/types.h>
typedef unsigned char u8;
#define HZ 100
#define CHARGER_ENABLE_KEY "ACEN"
#define pr_info(...) (strcpy(prefix,"info"),printf("    " __VA_ARGS__))
#define pr_warn pr_info
#define pr_err pr_info
static char prefix[8];
struct mutex{int l;}; 
#define DEFINE_MUTEX(x) struct mutex x
static void mutex_lock(struct mutex*m){ if(m->l){puts("DEADLOCK");exit(9);} m->l=1; }
static void mutex_unlock(struct mutex*m){ m->l=0; }
struct work_struct{int x;}; struct delayed_work{void(*f)(struct work_struct*);long at;};
#define DECLARE_DELAYED_WORK(n,fn) struct delayed_work n={fn,-1}
static unsigned long jiffies=1000; static void*system_percpu_wq;
#define time_after(a,b) ((long)((b)-(a))<0)
static void schedule_delayed_work(struct delayed_work*w,long d){w->at=jiffies+d;}
static void mod_delayed_work(void*q,struct delayed_work*w,long d){w->at=jiffies+d;}
static void msleep(int m){}
static int acen=1, fail=0, ignore=0, charge, full_charge=10399000, volt=8000000, temp=300, psy_ok=1, drop=7000;
static int applesmc_write_key(const char*k,const u8*b,u8 l){ if(strcmp(k,"ACEN"))exit(8); if(fail&&*b==1)return -5; if(!ignore||*b==1)acen=*b; return 0; }
static int applesmc_read_key(const char*k,u8*b,u8 l){ *b=acen; return 0; }
enum power_supply_property{POWER_SUPPLY_PROP_CHARGE_NOW,POWER_SUPPLY_PROP_CHARGE_FULL,POWER_SUPPLY_PROP_VOLTAGE_NOW,POWER_SUPPLY_PROP_TEMP};
union power_supply_propval{int intval;}; struct power_supply{int x;}; static struct power_supply P;
static int refs;
static struct power_supply*power_supply_get_by_name(const char*n){ if(!psy_ok)return 0; refs++; return &P; }
static void power_supply_put(struct power_supply*p){refs--;}
static int power_supply_get_property(struct power_supply*p,enum power_supply_property q,union power_supply_propval*v){ v->intval=q==0?charge:q==1?full_charge:q==2?volt:temp; return 0; }
struct device{int x;}; struct device_attribute{int x;};
#define sysfs_emit(b,...) sprintf(b,__VA_ARGS__)
static int kstrtou8(const char*s,int b,u8*o){char*e;long v=strtol(s,&e,b);if(e==s||v<0||v>255)return -22;*o=v;return 0;}
#define EIO 5
#define EINVAL 22
#define ERANGE 34
#define EBUSY 16
#define CHARGE_LIMIT_MAX 100
#define READ_ONCE(x) (x)
#define module_param(...)
#define MODULE_PARM_DESC(...)
#define power_supply_get_property_direct power_supply_get_property
static void cancel_delayed_work_sync(struct delayed_work*w){w->at=-1;}
static int bclm=80;
static int charge_limit_get(u8*v){*v=bclm;return 0;}
#include "estratto.h"
static int store(const char*s){return discharge_to_store(0,0,s,strlen(s));}
static int step(void){ if(discharge_work.at<0)return 0; jiffies=discharge_work.at; discharge_work.at=-1; if(!acen)charge-=drop; discharge_work_fn(0); return 1; }
static int run(int max){int n=0; while(n<max&&step())n++; return n;}
static void reset(void){ acen=1;fail=ignore=0;charge=10162000;volt=8000000;temp=300;psy_ok=1;drop=7000;discharge_active=discharge_stopping=false;discharge_work.at=-1; }
static int failures;
#define OK(n,c) do{int _c=(c);printf("%s  %s\n",_c?"OK    ":"FAIL  ",n);failures+=!_c;}while(0)
int main(void){
 int r;
 reset(); r=store("80"); OK("start: charger ignored",r>0&&acen==0); run(100000); OK("stops at 80% and re-enables the charger",acen==1&&!discharge_active&&charge*100.0/full_charge>79.8&&charge*100.0/full_charge<=80.0); OK("no work left queued",discharge_work.at<0);
 reset(); OK("49 refused",store("49")<0&&acen==1); OK("100 refused",store("100")<0&&acen==1); OK("text refused",store("abc")<0&&acen==1);
 reset(); charge=7000000; OK("already below target: does not start",store("80")<0&&acen==1);
 reset(); ignore=1; OK("SMC ignores the command: error",store("80")<0&&acen==1&&!discharge_active);
 reset(); store("80"); run(5); psy_ok=0; step(); OK("battery unreadable: stop",acen==1);
 reset(); store("80"); run(5); volt=7100000; step(); OK("low voltage: stop",acen==1);
 reset(); store("80"); run(5); temp=460; step(); OK("hot battery: stop",acen==1);
 reset(); store("80"); drop=0; run(100000); OK("charge not moving: stop within 21 minutes",acen==1&&!discharge_active);
 reset(); charge=10300000; drop=100; store("50"); r=run(100000); OK("12 hour limit: stop",acen==1&&r>=8640&&r<=8642);
 reset(); store("80"); run(3); OK("manual stop",store("0")>0&&acen==1);
 reset(); store("80"); fail=1; r=store("0"); run(3); OK("failed stop: error and retries",r<0&&acen==0&&discharge_active); fail=0; run(1); OK("...and re-enabled on the first good try",acen==1&&!discharge_active);
 reset(); store("80"); fail=1; OK("suspend blocked if the charger does not come back",discharge_stop("suspend")<0); fail=0; OK("suspend: charger re-enabled",discharge_stop("suspend")==0&&acen==1);
 reset(); acen=0; OK("0 always re-enables, even with no discharge running",store("0")>0&&acen==1);
 #define AUTO() do{auto_work.at=-1;auto_discharge_kick();if(auto_work.at>=0){jiffies=auto_work.at;auto_work.at=-1;auto_work_fn(0);}}while(0)
 reset(); has_discharge=true; auto_discharge=false; bclm=80; AUTO(); OK("automatic off: does not start",acen==1);
 reset(); auto_discharge=true; AUTO(); OK("limit 80 with full battery: discharges by itself",acen==0&&discharge_target==80); run(100000); OK("...down to 80%, then charger on",acen==1&&!discharge_active&&charge*100.0/full_charge<=80.0);
 AUTO(); OK("...and does not restart at once",acen==1);
 reset(); charge=full_charge/100*82; AUTO(); OK("82% with limit 80: within margin, does not start",acen==1);
 reset(); AUTO(); bclm=100; AUTO(); OK("maximum charge: stops the discharge",acen==1&&!discharge_active); AUTO(); OK("limit 100: never discharges",acen==1);
 reset(); bclm=80; temp=460; AUTO(); OK("hot battery: automatic does not start",acen==1);
 reset(); AUTO(); auto_discharge_cancel(); discharge_stop("suspend"); OK("suspend: charger on",acen==1); AUTO(); OK("resume: discharge starts again",acen==0);
 reset(); AUTO(); fail=1; discharge_stop("suspend"); AUTO(); OK("failed stop: automatic does not override it",discharge_stopping); fail=0; run(1); OK("...and the charger comes back",acen==1);
 reset(); has_discharge=false; AUTO(); OK("driver unloading: no start",acen==1);
 OK("battery references released",refs==0);
 printf("failures: %d\n",failures); return failures; }
