/// A deliberately FICTIONAL GTFS-JP feed used only by automated tests.
/// Station names (甲駅, 乙駅 …) and services are invented for testing and are
/// never bundled into the application (§36: no fictional schedules in the app).
library;

const fictionalFeed = <String, String>{
  'agency.txt': '''agency_id,agency_name,agency_url,agency_timezone,agency_lang
TEST,テスト鉄道,https://example.invalid,Asia/Tokyo,ja
''',
  'stops.txt': '''stop_id,stop_name,stop_lat,stop_lon,zone_id,location_type,parent_station,platform_code,stop_code
KO,甲駅,43.00,141.00,Z1,1,,,T01
KO_1,甲駅,43.00,141.00,Z1,0,KO,1,
OTSU,乙駅,43.00,141.10,Z1,0,,2,T02
HEI,丙駅,43.00,141.20,Z2,0,,3,T03
TEI,丁駅,43.00,141.30,Z3,0,,1,T04
BO,戊駅,43.10,141.20,Z3,0,,1,T05
KI,己駅,43.00,141.50,Z3,0,,1,T06
''',
  'routes.txt': '''route_id,agency_id,route_short_name,route_long_name,route_type,route_color
L1,TEST,,テスト本線,2,39FF14
L2,TEST,,テスト支線,2,00FFFF
L3,TEST,,テスト直通線,2,FF00FF
''',
  'calendar.txt': '''service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date
ALL,1,1,1,1,1,1,1,20260101,20271231
''',
  'calendar_dates.txt': '''service_id,date,exception_type
ALL,20261224,2
''',
  'trips.txt': '''route_id,service_id,trip_id,trip_headsign,trip_short_name,block_id
L1,ALL,local0600,丁駅,普通,
L1,ALL,rapid0605,丁駅,快速エアポート1号,
L1,ALL,ltd0700,丁駅,特急ライラック1号,
L2,ALL,b0622,戊駅,普通,
L2,ALL,b0625,戊駅,普通,
L2,ALL,b0635,戊駅,普通,
L1,ALL,late2350,丁駅,普通,
L1,ALL,thru0800a,丁駅,普通,BLK1
L3,ALL,thru0800b,己駅,普通,BLK1
''',
  'stop_times.txt': '''trip_id,arrival_time,departure_time,stop_id,stop_sequence,pickup_type,drop_off_type,shape_dist_traveled
local0600,06:00:00,06:00:00,KO_1,1,0,0,0
local0600,06:10:00,06:10:00,OTSU,2,0,0,8100
local0600,06:20:00,06:20:00,HEI,3,0,0,16200
local0600,06:30:00,06:30:00,TEI,4,0,0,24300
rapid0605,06:05:00,06:05:00,KO_1,1,0,0,0
rapid0605,06:15:00,06:15:00,HEI,2,0,0,16200
rapid0605,06:22:00,06:22:00,TEI,3,0,0,24300
ltd0700,07:00:00,07:00:00,KO_1,1,0,0,0
ltd0700,07:15:00,07:15:00,TEI,2,0,0,24300
b0622,06:22:00,06:22:00,HEI,1,0,0,
b0622,06:37:00,06:37:00,BO,2,0,0,
b0625,06:25:00,06:25:00,HEI,1,0,0,
b0625,06:40:00,06:40:00,BO,2,0,0,
b0635,06:35:00,06:35:00,HEI,1,0,0,
b0635,06:50:00,06:50:00,BO,2,0,0,
late2350,23:50:00,23:50:00,KO_1,1,0,0,
late2350,24:00:00,24:00:00,OTSU,2,0,0,
late2350,24:10:00,24:10:00,HEI,3,0,0,
late2350,24:20:00,24:20:00,TEI,4,0,0,
thru0800a,08:00:00,08:00:00,KO_1,1,0,0,
thru0800a,08:30:00,08:30:00,TEI,2,0,0,
thru0800b,08:32:00,08:32:00,TEI,1,0,0,
thru0800b,08:50:00,08:50:00,KI,2,0,0,
''',
  'transfers.txt': '''from_stop_id,to_stop_id,transfer_type,min_transfer_time
HEI,HEI,2,180
''',
  'fare_attributes.txt': '''fare_id,price,currency_type,payment_method,transfers
F1,210,JPY,0,0
F2,640,JPY,0,0
F3,450,JPY,0,0
''',
  'fare_rules.txt': '''fare_id,origin_id,destination_id
F1,Z1,Z1
F3,Z1,Z2
F2,Z1,Z3
''',
  'translations.txt': '''table_name,field_name,language,translation,record_id,field_value
stops,stop_name,ja-Hrkt,こうえき,,甲駅
stops,stop_name,ja-Hrkt,おつえき,,乙駅
stops,stop_name,ja-Hrkt,ヘイエキ,,丙駅
stops,stop_name,en,Ko,,甲駅
''',
};
