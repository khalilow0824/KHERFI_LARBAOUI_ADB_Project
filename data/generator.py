"""Reproducible simulated data for the Weather Sensor Network project.
Run with Python 3 (standard library only). Only CSV files are generated.
PostgreSQL generates alerts automatically when measurements are imported.
"""
import csv
import math
import random
from datetime import datetime, timedelta
from pathlib import Path

DATA = Path(__file__).resolve().parent
rng = random.Random(20261204)

station = [
    (1,'ST01','Algiers Station','Algiers',36.7538,3.0588),
    (2,'ST02','Oran Station','Oran',35.6971,-0.6308),
    (3,'ST03','Constantine Station','Constantine',36.3650,6.6147),
    (4,'ST04','Biskra Station','Biskra',34.8504,5.7280),
    (5,'ST05','Tamanrasset Station','Tamanrasset',22.7850,5.5228),
]
sensor_type = [(1,'Temperature','°C'),(2,'Humidity','%'),(3,'Pressure','hPa'),(4,'Wind Speed','m/s'),(5,'Precipitation','mm')]
# Each station has one sensor of each type. Thresholds are project-defined,
# not official meteorological warning thresholds. Pressure is sea-level adjusted.
thresholds = [
    [35,85,1020,10,4], [36,85,1020,11,4], [37,80,1020,11,4],
    [43,65,1018,12,4], [38,65,1018,12,4],
]
sensor = []
for sid in range(1,6):
    for tid in range(1,6):
        sensor.append(((sid-1)*5+tid,sid,tid,'2026-01-15',thresholds[sid-1][tid-1]))

names = [('Amine','Benali'),('Sara','Mansouri'),('Yacine','Haddad'),('Nadia','Bouzid'),('Omar','Saidi'),('Meriem','Amrani'),('Karim','Belaid'),('Ines','Rahmani'),('Adel','Kaci'),('Rania','Hamdi')]
technician = [(i,a,b,f'{a.lower()}.{b.lower()}@example.com') for i,(a,b) in enumerate(names,1)]

start = datetime(2026,7,1)
maintenance = []
maintenance_technician = []
maintenance_kinds = [('Cleaning','Clean the sensor and remove dust.'),('Calibration','Check sensor readings and calibrate.'),('Repair','Inspect and repair sensor connections.'),('Replacement','Replace a faulty sensor component.')]
for i in range(1,31):
    sid = ((i-1)%25)+1
    when = start + timedelta(days=(i*3)%10, hours=8+(i%7))
    if i in (29,30):
        when = start+timedelta(days=9,hours=16+i%2)
    kind, description = maintenance_kinds[(i-1)%4]
    end = None if i in (29,30) else when+timedelta(hours=1+i%3)
    maintenance.append((i,sid,when,end,kind,description))
    if i <= 28:
        first = ((i-1)%10)+1
        maintenance_technician.append((i,first))
        if i <=17:
            maintenance_technician.append((i,((first+2)%10)+1))

# Station-dependent summer profiles; all values are synthetic, not observations.
temp_mean = [28,29,29,37,32]
temp_amp = [6,7,9,9,8]
humidity_mean = [65,62,47,23,29]
wind_mean = [4.5,5.0,3.8,5.4,5.8]
pressure_base = [1014,1014,1013,1011,1012]
missing_rate = [.025,.035,.04,.065,.055]
invalid_rate = [.015,.02,.025,.04,.035]
# Per-station, per-day/hour simulated weather patterns, shared across sensor types.
daily_temp = [[rng.gauss(0,1.6) for _ in range(10)] for _ in station]
daily_pressure = [[rng.gauss(0,3) for _ in range(10)] for _ in station]
rain_events = {(1,2,17):5.8,(1,2,18):2.4,(2,6,15):4.7,(2,6,16):1.3,(3,4,19):7.1,(3,4,20):3.5,(5,8,16):6.4,(5,8,17):2.1}
measurement = []
for sensor_id, sid, tid, _, threshold in sensor:
    j=sid-1
    for h in range(240):
        day,hour=divmod(h,24)
        cycle=math.cos(2*math.pi*(hour-15)/24)
        stamp=start+timedelta(hours=h)
        if tid==1:
            val=temp_mean[j]+temp_amp[j]*cycle+daily_temp[j][day]+rng.gauss(0,.8)
        elif tid==2:
            val=max(8,min(100,humidity_mean[j]-15*cycle+rng.gauss(0,5)))
        elif tid==3:
            val=pressure_base[j]+daily_pressure[j][day]+1.3*math.cos(2*math.pi*hour/12)+rng.gauss(0,.5)
        elif tid==4:
            val=max(0,wind_mean[j]+1.5*cycle+rng.gauss(0,2.0)+(rng.uniform(4,8) if rng.random()<.04 else 0))
        else:
            val=rain_events.get((sid,day,hour),0)
            if val==0 and rng.random()<(.035 if sid in (1,2,3) else .012):
                val=rng.uniform(.1,1.8)
        # More missing readings during a recorded intervention.
        in_maintenance=any(m[1]==sensor_id and m[2]<=stamp and (m[3] is None or stamp<m[3]) for m in maintenance)
        p=rng.random()
        miss=min(.5,missing_rate[j]+(.25 if in_maintenance else 0))
        if p<miss:
            value,status=None,'missing'
        elif p<miss+invalid_rate[j]:
            value,status={1:999,2:150,3:1400,4:-10,5:-5}[tid],'invalid'
        else:
            value,status=round(val,2),'valid'
        measurement.append(((sensor_id-1)*240+h+1,sensor_id,stamp,value,status))

# Output order matches the existing PostgreSQL schema.
tables = [
    ('station',['station_id','station_code','station_name','city','latitude','longitude'],station),
    ('sensor_type',['type_id','type_name','unit'],sensor_type),
    ('sensor',['sensor_id','station_id','type_id','installation_date','upper_threshold'],sensor),
    ('technician',['technician_id','first_name','last_name','email'],technician),
    ('maintenance',['maintenance_id','sensor_id','start_at','end_at','maintenance_type','description'],maintenance),
    ('maintenance_technician',['maintenance_id','technician_id'],maintenance_technician),
    ('measurement',['measurement_id','sensor_id','measured_at','value','quality_status'],measurement),
]

# Basic integrity checks before writing files.
assert [len(x[2]) for x in tables]==[5,5,25,10,30,45,6000]
assert len({s[1] for s in station})==5
assert len({s[1] for s in sensor_type})==5
assert len({t[3] for t in technician})==10
assert len({(m[1],m[2]) for m in measurement})==6000
assert len(set(maintenance_technician))==45
assert all(-90<=s[4]<=90 and -180<=s[5]<=180 for s in station)
assert all((m[4]=='missing')==(m[3] is None) for m in measurement)
assert all(m[4] in ('valid','invalid','missing') for m in measurement)
assert all(m[3] is None or m[3]>=m[2] for m in maintenance)
assert all(s[1] in {r[0] for r in station} and s[2] in {r[0] for r in sensor_type} for s in sensor)
assert all(m[1] in {s[0] for s in sensor} for m in measurement+maintenance)
assert all(m in {r[0] for r in maintenance} and t in {r[0] for r in technician} for m,t in maintenance_technician)
for name,cols,rows in tables:
    if name!='maintenance_technician':
        assert len({r[0] for r in rows})==len(rows)
    with (DATA/f'{name}.csv').open('w',newline='',encoding='utf-8') as f:
        writer=csv.writer(f);writer.writerow(cols);writer.writerows(rows)

# Alerts must be produced by the PostgreSQL trigger, never inserted from this generator.
expected_alerts=sum(m[4]=='valid' and m[3]>sensor[m[1]-1][4] for m in measurement)
print('Rows:', {name:len(rows) for name,_,rows in tables})
print('Measurement statuses:', {q:sum(m[4]==q for m in measurement) for q in ('valid','invalid','missing')})
print('Expected trigger-generated alerts:',expected_alerts)

print("CSV folder:", DATA.resolve())
