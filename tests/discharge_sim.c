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
#define CHARGER_PRESENT_KEY "ACIN"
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
static void auto_discharge_kick(void);
#define time_after(a,b) ((long)((b)-(a))<0)
static void schedule_delayed_work(struct delayed_work*w,long d){w->at=jiffies+d;}
static void mod_delayed_work(void*q,struct delayed_work*w,long d){w->at=jiffies+d;}
static void msleep(int m){ jiffies+=m*HZ/1000+1; }
static int led=100, led_writes=0, led_ignore=0, led_acen;
static int plugged=1, present_fail=0;
static int acen=1, fail=0, ignore=0, charge, full_charge=10399000, volt=8000000, temp=300, psy_ok=1, drop=7000, jitter=1, read_fail=0, limit_fail=0;
static int applesmc_write_key(const char*k,const u8*b,u8 l){ if(!strcmp(k,"BFCL")){ led_writes++; led_acen=acen; if(!led_ignore)led=*b; return 0; } if(strcmp(k,"ACEN"))exit(8); if(fail&&*b==1)return -5; if(!plugged)return 0; if(!ignore||*b==1)acen=*b; return 0; }
static int applesmc_read_key(const char*k,u8*b,u8 l){ if(read_fail)return -5; if(!strcmp(k,"ACIN")){ if(present_fail)return -5; *b=plugged; return 0; } *b=strcmp(k,"BFCL")?acen:led; return 0; }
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
#define CHARGE_LIMIT_MIN 50
#define CHARGE_LIMIT_MAX 100
#define READ_ONCE(x) (x)
#define module_param(...)
#define MODULE_PARM_DESC(...)
#define power_supply_get_property_direct power_supply_get_property
static void cancel_delayed_work_sync(struct delayed_work*w){w->at=-1;}
static int bclm=80;
static int charge_limit_get(u8*v){if(limit_fail)return -5;*v=bclm;return 0;}
#include "estratto.h"
static int store(const char*s){return discharge_to_store(0,0,s,strlen(s));}
static int step(void){ if(discharge_work.at<0)return 0; jiffies=discharge_work.at; discharge_work.at=-1; if(!acen){charge-=drop; volt+=(jitter=-jitter)*1000;} discharge_work_fn(0); return 1; }
static int run(int max){int n=0; while(n<max&&step())n++; return n;}
static void cable(int on){ plugged=on; acen=on; }
static void reset(void){ plugged=1;present_fail=0;acen=1;fail=ignore=0;charge=10162000;volt=8000000;temp=300;psy_ok=1;drop=7000;jitter=1;read_fail=limit_fail=0;auto_work.at=-1;discharge_active=discharge_stopping=false;discharge_work.at=-1; }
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
 reset(); store("80"); run(3); drop=0; jitter=0; { long t=jiffies; run(100000); OK("frozen readings: stop within 3 minutes",acen==1&&!discharge_active&&jiffies-t<180*HZ); }
 reset(); acen=0; discharge_recover(); OK("load with charger off: back on",acen==1&&!discharge_active);
 reset(); acen=0; fail=1; discharge_recover(); OK("load, charger does not come back: supervised",acen==0&&discharge_active&&discharge_work.at>=0); fail=0; run(1); OK("...and back on the first good try",acen==1&&!discharge_active&&discharge_work.at<0);
 reset(); acen=0; read_fail=1; discharge_recover(); OK("load, state unreadable: supervised",discharge_active); read_fail=0; run(1); OK("...then charger on",acen==1&&!discharge_active);
 reset(); discharge_recover(); OK("load with charger on: nothing to do",acen==1&&!discharge_active&&discharge_work.at<0);
 reset(); has_discharge=auto_discharge=true; bclm=80; AUTO(); bclm=100; limit_fail=1; AUTO(); OK("limit unreadable: tries again",acen==0&&auto_work.at>=0); limit_fail=0; auto_work.at=-1; auto_work_fn(0); OK("...then maximum charge stops the discharge",acen==1);
 reset(); bclm=80; charge=full_charge/100*86; AUTO(); r=acen; bclm=90; AUTO(); OK("limit raised to 90 at 86%: automatic discharge stops",r==0&&acen==1&&!discharge_active);
 reset(); bclm=80; AUTO(); bclm=70; AUTO(); OK("limit lowered: new target",acen==0&&discharge_target==70);
 reset(); auto_discharge=false; bclm=90; store("60"); AUTO(); OK("manual discharge is not touched by the limit",acen==0&&discharge_target==60);
 reset(); store("80"); fail=1; { long t=jiffies; discharge_stop_final("shutdown"); OK("shutdown with dead SMC: insists, then gives up",acen==0&&jiffies-t>=5*HZ&&jiffies-t<10*HZ); } fail=0; discharge_stop_final("shutdown"); OK("shutdown: charger on",acen==1);
 reset(); has_discharge=has_led=true; auto_discharge=false; led=100; bclm=80; AUTO(); OK("limit 80: LED green from 75",led==75&&acen==1);
 led_writes=0; AUTO(); OK("LED already right: no write",led_writes==0);
 bclm=100; AUTO(); OK("maximum charge: LED green at 100",led==100);
 { led=100; led_writes=0; bclm=200; AUTO(); bclm=10; AUTO(); OK("odd limit from the SMC: LED untouched",led_writes==0); }
 reset(); led=75; bclm=100; store("80"); AUTO(); OK("charger first, LED after",led==100&&led_acen==1);
 led_ignore=1; auto_discharge=true; bclm=80; AUTO(); OK("LED refused: the discharge works anyway",led==100&&acen==0&&discharge_active); led_ignore=0; discharge_stop("test");
 has_led=false; auto_discharge=false; led_writes=0; AUTO(); OK("no LED key: never written",led_writes==0);
 reset(); has_discharge=true; cable(0); discharge_recover(); OK("load without charger: suspend allowed",discharge_suspend()==0);
 OK("...nothing runs while asleep",discharge_work.at<0); discharge_resume(); r=run(20); OK("...waits quietly, every 30 s",r==20&&discharge_work.at-jiffies==30*HZ);
 cable(1); acen=0; run(1); OK("...charger connected but still ignored: enabled",acen==1&&!discharge_active&&discharge_work.at<0);
 reset(); cable(0); discharge_recover(); cable(1); run(1); OK("charger connected later: back to normal",acen==1&&!discharge_active&&discharge_work.at<0);
 reset(); store("80"); run(3); cable(0); run(1); OK("unplugged during a discharge: stops",discharge_stopping); OK("...suspend allowed",discharge_suspend()==0); discharge_resume(); cable(1); run(1); OK("...and normal when plugged in",acen==1&&!discharge_active);
 reset(); cable(0); OK("no charger: discharge refused",store("80")<0&&!discharge_active); OK("no charger: 0 is not an error",store("0")>0);
 reset(); cable(0); discharge_recover(); { long t=jiffies; discharge_stop_final("shutdown"); OK("no charger: shutdown does not wait",jiffies-t<HZ); }
 reset(); store("80"); fail=1; OK("charger connected and dead SMC: suspend refused",discharge_suspend()<0&&discharge_work.at>=0);
 reset(); cable(0); present_fail=1; discharge_recover(); OK("presence unreadable: suspend refused",discharge_suspend()<0);
 reset(); bclm=80; auto_discharge=true; cable(0); AUTO(); OK("no charger: automatic does not start",!discharge_active); auto_discharge=false;
 OK("battery references released",refs==0);
 printf("failures: %d\n",failures); return failures; }
