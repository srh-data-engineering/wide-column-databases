#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# SRH Hochschule Heidelberg — Data Engineering 1
# Lecture 12 — Wide-Column & Key-Value Databases
# Lab Environment Setup Script
#
# PURPOSE : Installs Docker + Python venv, starts containers, and writes all
#           Python lab scripts for Redis, Cassandra, and Neo4j.
#
# TARGET  : Ubuntu 22.04 (VirtualBox / UTM VM on macOS or Windows host)
#
# Usage   :
#   bash wide_column_setup.sh
#   source ~/wide-column-lab/venv/bin/activate
#   cd ~/wide-column-lab
#   bash lab.sh check_setup.py
# ─────────────────────────────────────────────────────────────────────────────
set -e

G='\033[0;32m'; O='\033[0;33m'; R='\033[0;31m'; B='\033[1;34m'; N='\033[0m'
LAB="$HOME/wide-column-lab"

banner() { echo -e "\n${B}▸ $1${N}"; }
ok()     { echo -e "${G}  ✓ $1${N}"; }
warn()   { echo -e "${O}  ! $1${N}"; }
err()    { echo -e "${R}  ✗ $1${N}"; }

echo -e "${O}"
echo "  ╔══════════════════════════════════════════════════════════════╗"
echo "  ║   SRH Hochschule Heidelberg — Data Engineering 1           ║"
echo "  ║   Lecture 12 — Wide-Column & Key-Value Databases           ║"
echo "  ║   Lab Setup: Redis · Cassandra · Neo4j (Python venv)       ║"
echo "  ╚══════════════════════════════════════════════════════════════╝"
echo -e "${N}"

# ── 0. Prompt for sudo password upfront ──────────────────────────────────────
banner "Requesting sudo privileges (enter your password once)"
sudo -v
ok "Sudo credentials cached"

# ── 1. System packages ────────────────────────────────────────────────────────
banner "Installing system packages (requires sudo)"
sudo apt-get update -qq
sudo apt-get install -y -qq python3 python3-pip python3-venv curl
ok "Python packages ready"

# ── 2. Docker ─────────────────────────────────────────────────────────────────
banner "Installing Docker (official install script)"
if command -v docker &>/dev/null; then
  ok "Docker already installed: $(docker --version)"
else
  curl -fsSL https://get.docker.com -o /tmp/get-docker.sh
  sudo sh /tmp/get-docker.sh
  rm /tmp/get-docker.sh
fi
sudo systemctl start docker
sudo systemctl enable docker --quiet
sudo usermod -aG docker "$USER"
warn "Group change takes effect on next login."
warn "To apply immediately (without logout): run 'newgrp docker' in your terminal."
ok "Docker ready: $(docker --version)"

# ── 3. Project folder ─────────────────────────────────────────────────────────
banner "Creating project folder: $LAB"
mkdir -p "$LAB"
cd "$LAB"
ok "Folder: $LAB"

# ── 4. Python virtual environment ─────────────────────────────────────────────
banner "Creating Python virtual environment"
python3 -m venv venv
source venv/bin/activate
pip install -q --upgrade pip
ok "venv ready at $LAB/venv/"

# ── 5. Python libraries ───────────────────────────────────────────────────────
banner "Installing Python libraries: redis · cassandra-driver · neo4j"
pip install -q redis "cassandra-driver" "neo4j"
ok "redis installed  ($(pip show redis 2>/dev/null | grep Version | awk '{print $2}'))"
ok "cassandra-driver installed  ($(pip show cassandra-driver 2>/dev/null | grep Version | awk '{print $2}'))"
ok "neo4j installed  ($(pip show neo4j 2>/dev/null | grep Version | awk '{print $2}'))"

# ── 6. Start Docker containers ────────────────────────────────────────────────
banner "Pulling and starting Docker containers (Redis · Cassandra · Neo4j)"

echo "  Pulling redis:7 ..."
sudo docker pull -q redis:7
sudo docker rm -f redis-lab 2>/dev/null || true
sudo docker run -d --name redis-lab -p 6379:6379 redis:7
ok "redis-lab started on port 6379"

echo "  Pulling cassandra:4.1 ..."
sudo docker pull -q cassandra:4.1
sudo docker rm -f cass-lab 2>/dev/null || true
sudo docker run -d --name cass-lab -p 9042:9042 cassandra:4.1
ok "cass-lab started on port 9042 (takes ~40 s to become ready — script will wait)"

echo "  Pulling neo4j:5 ..."
sudo docker pull -q neo4j:5
sudo docker rm -f neo4j-lab 2>/dev/null || true
sudo docker run -d --name neo4j-lab \
  -p 7474:7474 -p 7687:7687 \
  -e NEO4J_AUTH=neo4j/password123 \
  neo4j:5
ok "neo4j-lab started on ports 7474 (browser) and 7687 (bolt)"

# ── 7. Wait for Cassandra ─────────────────────────────────────────────────────
banner "Waiting for Cassandra to become ready (up to 180 s)"
echo "  Polling cass-lab CQL port 9042 ..."
i=0
until sudo docker exec cass-lab cqlsh -e "DESCRIBE KEYSPACES" 2>/dev/null 1>/dev/null; do
  sleep 5; i=$((i+5)); echo -n "."
  [ $i -ge 180 ] && { echo; err "Cassandra did not start in 180 s. Try running: sudo docker logs cass-lab"; exit 1; }
done
echo
ok "Cassandra CQL port 9042 is ready"

# ═════════════════════════════════════════════════════════════════════════════
# 8. Write all lab Python scripts
# ═════════════════════════════════════════════════════════════════════════════
banner "Writing lab Python scripts"

# ── check_setup.py ────────────────────────────────────────────────────────────
cat > check_setup.py << 'PYEOF'
"""
check_setup.py — Pre-flight verification for the Wide-Column & KV Lab

Lecture 12 — Wide-Column & Key-Value Databases
SRH Hochschule Heidelberg · Data Engineering 1

Checks:
  • Python version
  • redis, cassandra-driver, neo4j libraries
  • Docker daemon reachable
  • redis-lab / cass-lab / neo4j-lab containers running
  • Basic connectivity to each database

Run:  bash lab.sh check_setup.py
"""
import sys, subprocess

SEP = "=" * 60
print(SEP)
print("Wide-Column Lab — Pre-flight Check")
print(SEP)
print(f"\nPython: {sys.version}\n")

missing = []

# ── Library checks ─────────────────────────────────────────────────────────────
print("  Python libraries:")
libs = [("redis", "redis"), ("cassandra-driver", "cassandra"), ("neo4j", "neo4j")]
for display, mod in libs:
    try:
        m = __import__(mod)
        ver = getattr(m, "__version__", "?")
        print(f"    {display:<22} OK  (v{ver})")
    except ImportError:
        print(f"    {display:<22} MISSING  → pip install {display}")
        missing.append(display)

# ── Docker daemon ─────────────────────────────────────────────────────────────
print("\n  Docker:")
try:
    r = subprocess.run(["sudo", "docker", "info"], capture_output=True, text=True, timeout=10)
    if r.returncode == 0:
        print(f"    {'daemon':<22} OK")
    else:
        print(f"    {'daemon':<22} NOT RUNNING  → sudo systemctl start docker")
        missing.append("Docker daemon")
except FileNotFoundError:
    print(f"    {'docker':<22} NOT INSTALLED")
    missing.append("Docker")

# ── Container status ──────────────────────────────────────────────────────────
print("\n  Containers:")
containers = [
    ("redis-lab",  6379,  "Redis"),
    ("cass-lab",   9042,  "Cassandra"),
    ("neo4j-lab",  7687,  "Neo4j"),
]
for name, port, label in containers:
    r = subprocess.run(
        ["sudo", "docker", "ps", "--filter", f"name=^{name}$", "--format", "{{.Status}}"],
        capture_output=True, text=True
    )
    status = r.stdout.strip()
    if status:
        print(f"    {name:<14} :{port}  {label:<12} {status}")
    else:
        print(f"    {name:<14} :{port}  {label:<12} NOT RUNNING → re-run wide_column_setup.sh")
        missing.append(name)

# ── Connectivity checks ───────────────────────────────────────────────────────
print("\n  Connectivity:")

# Redis
try:
    import redis as redislib
    r = redislib.Redis(host='localhost', port=6379, decode_responses=True)
    r.ping()
    print(f"    {'Redis':<22} OK  (PONG received)")
except Exception as e:
    print(f"    {'Redis':<22} FAIL — {e}")
    missing.append("Redis connection")

# Cassandra
try:
    from cassandra.cluster import Cluster
    cluster = Cluster(['localhost'], port=9042, connect_timeout=10)
    session = cluster.connect()
    session.execute("SELECT release_version FROM system.local")
    cluster.shutdown()
    print(f"    {'Cassandra':<22} OK  (system.local reachable)")
except Exception as e:
    print(f"    {'Cassandra':<22} FAIL — {e}")
    missing.append("Cassandra connection")

# Neo4j
try:
    from neo4j import GraphDatabase
    driver = GraphDatabase.driver("bolt://localhost:7687", auth=("neo4j", "password123"))
    with driver.session() as s:
        s.run("RETURN 1").single()
    driver.close()
    print(f"    {'Neo4j':<22} OK  (bolt reachable)")
except Exception as e:
    print(f"    {'Neo4j':<22} FAIL — {e}")
    missing.append("Neo4j connection")

print()
if missing:
    print(f"[!] Issues found: {', '.join(missing)}")
    print("    Re-run:  bash wide_column_setup.sh")
else:
    print(SEP)
    print("All checks passed — ready for the lab!")
    print(SEP)
    print("\n  Run the labs:")
    print("    bash lab.sh redis_lab.py")
    print("    bash lab.sh cassandra_lab.py")
    print("    bash lab.sh neo4j_lab.py")
    print("    bash lab.sh wide_column_lab.py   # full deliverable")
PYEOF
ok "check_setup.py written"

# ── redis_lab.py ──────────────────────────────────────────────────────────────
cat > redis_lab.py << 'PYEOF'
"""
redis_lab.py — Redis Key-Value Store Lab (Lecture 12, Section 2)

Lecture 12 — Wide-Column & Key-Value Databases
SRH Hochschule Heidelberg · Data Engineering 1

Covers:
  • Redis as an in-memory key-value / data-structure store
  • Hash (HSET/HGETALL) for structured values
  • TTL / EXPIRE for cache invalidation
  • Sorted Set (ZADD/ZREVRANGE) for real-time rankings
  • Atomic INCR for race-condition-free counters

Scenario: Smart City Sensor Cache
  You are a data engineer at a Heidelberg smart-city startup.
  Sensors send temperature/humidity readings every 30 s.
  Redis caches the *latest* reading per sensor for a live dashboard.

Run:  bash lab.sh redis_lab.py
"""
import redis, time

SEP  = "=" * 62
sep2 = "-" * 62

def main():
    print(SEP)
    print("Redis Lab — Smart City Sensor Cache")
    print("Lecture 12: Key-Value Stores · Redis Data Structures")
    print(SEP)

    r = redis.Redis(host='localhost', port=6379, decode_responses=True)

    try:
        r.ping()
        print("\n[OK] Connected to Redis on localhost:6379\n")
    except redis.ConnectionError as e:
        print(f"\n[ERR] Cannot connect to Redis: {e}")
        print("      Start container:  docker run -d --name redis-lab -p 6379:6379 redis:7")
        raise SystemExit(1)

    # Clean up from any previous run
    for key in r.scan_iter("sensor:*"):
        r.delete(key)
    r.delete("sensors:by_temp")

    # ── A. HSET: Store latest sensor reading ──────────────────────────────────
    print("\n--- A. HSET: Store latest sensor reading (Hash data type) ---")
    print("   Lecture: Hash maps a key to a dict — perfect for sensor state")

    r.hset("sensor:HD-001:latest", mapping={
        "location":  "Marktplatz",
        "temp_c":    "22.5",
        "humidity":  "65",
        "timestamp": "2024-10-01T14:30:00Z"
    })
    r.hset("sensor:HD-002:latest", mapping={
        "location":  "Bismarckplatz",
        "temp_c":    "21.0",
        "humidity":  "70",
        "timestamp": "2024-10-01T14:31:00Z"
    })
    r.hset("sensor:HD-003:latest", mapping={
        "location":  "Heidelberger Schloss",
        "temp_c":    "24.1",
        "humidity":  "58",
        "timestamp": "2024-10-01T14:32:00Z"
    })

    print("\n  HGETALL sensor:HD-001:latest →")
    data = r.hgetall("sensor:HD-001:latest")
    for k, v in data.items():
        print(f"    {k:<12} = {v}")

    temp = r.hget("sensor:HD-001:latest", "temp_c")
    print(f"\n  HGET sensor:HD-001:latest temp_c → {temp} °C")
    print("  (HGET retrieves a single field — O(1) lookup)")

    # ── B. EXPIRE: Cache invalidation with TTL ────────────────────────────────
    print("\n--- B. EXPIRE: Cache invalidation (TTL-based expiry) ---")
    print("   Lecture: Redis automatically deletes keys after TTL expires")
    print("   Use case: stale sensor data should not live forever in the cache")

    r.expire("sensor:HD-001:latest", 300)   # 5 minutes
    ttl = r.ttl("sensor:HD-001:latest")
    print(f"\n  EXPIRE sensor:HD-001:latest 300  →  TTL is now {ttl} seconds")
    print(f"  Key will auto-delete in ~{ttl//60} min {ttl%60} s — no manual cleanup needed")

    # Demonstrate persist (remove TTL)
    r.persist("sensor:HD-001:latest")
    ttl_after = r.ttl("sensor:HD-001:latest")
    print(f"  After PERSIST → TTL = {ttl_after}  (-1 means no expiry)")

    # ── C. Sorted Set: Real-time temperature ranking ───────────────────────────
    print("\n--- C. ZADD / ZREVRANGE: Real-time temperature ranking ---")
    print("   Lecture: Sorted Set keeps members ordered by score (float)")
    print("   Use case: live dashboard showing hottest sensors right now")

    r.zadd("sensors:by_temp", {"HD-001": 22.5, "HD-002": 21.0, "HD-003": 24.1})

    top = r.zrevrange("sensors:by_temp", 0, 2, withscores=True)
    print("\n  Top 3 hottest sensors (ZREVRANGE WITHSCORES):")
    for rank, (sensor, temp_score) in enumerate(top, 1):
        print(f"    #{rank}  {sensor}  →  {temp_score} °C")

    # Update a reading and re-rank
    r.zadd("sensors:by_temp", {"HD-004": 26.3})
    print("\n  New reading: HD-004 = 26.3 °C → inserting into sorted set...")
    top2 = r.zrevrange("sensors:by_temp", 0, 0, withscores=True)
    print(f"  New hottest sensor: {top2[0][0]} at {top2[0][1]} °C")

    # ── D. INCR: Atomic alert counter ─────────────────────────────────────────
    print("\n--- D. INCR: Atomic counter — no race conditions ---")
    print("   Lecture: INCR is a single atomic operation on the server")
    print("   Problem it solves: GET-then-SET by two concurrent workers loses a count")

    r.set("sensor:HD-001:alerts", 0)
    print("\n  Initial:  SET sensor:HD-001:alerts 0")

    v1 = r.incr("sensor:HD-001:alerts")
    print(f"  INCR #1 → {v1}  (temperature exceeded 25 °C)")
    v2 = r.incr("sensor:HD-001:alerts")
    print(f"  INCR #2 → {v2}  (temperature exceeded 25 °C again)")
    v3 = r.incr("sensor:HD-001:alerts")
    print(f"  INCR #3 → {v3}  (humidity dropped below 40%)")

    final = r.get("sensor:HD-001:alerts")
    print(f"\n  GET sensor:HD-001:alerts → {final}")
    print("  Why INCR and not GET+SET?")
    print("    If two servers both read '2' and each writes '3', one increment is lost.")
    print("    INCR is a single Redis command — it atomically reads and increments.")
    print("    No mutex, no transaction needed — Redis is single-threaded per command.")

    # ── E. Pipeline: Batch operations ─────────────────────────────────────────
    print("\n--- E. PIPELINE: Batch multiple commands to reduce round-trips ---")
    pipe = r.pipeline()
    for i in range(5):
        pipe.hset(f"sensor:HD-{100+i:03d}:latest", mapping={
            "temp_c": str(20.0 + i * 0.7),
            "humidity": str(60 + i * 2)
        })
    pipe.execute()
    total = sum(1 for _ in r.scan_iter("sensor:HD-1*:latest"))
    print(f"  Inserted 5 sensors via pipeline in a single round-trip → {total} new keys")

    print(f"\n{SEP}")
    print("Redis Lab Complete")
    print(SEP)
    print("  ✓ HSET / HGETALL / HGET  — Hash for structured sensor state")
    print("  ✓ EXPIRE / TTL / PERSIST — Cache invalidation")
    print("  ✓ ZADD / ZREVRANGE       — Real-time sorted rankings")
    print("  ✓ INCR                   — Atomic counters")
    print("  ✓ PIPELINE               — Batch round-trips")
    print(f"\n  Next: bash lab.sh cassandra_lab.py")

if __name__ == "__main__":
    main()
PYEOF
ok "redis_lab.py written"

# ── cassandra_lab.py ──────────────────────────────────────────────────────────
cat > cassandra_lab.py << 'PYEOF'
"""
cassandra_lab.py — Apache Cassandra Lab (Lecture 12, Section 4)

Lecture 12 — Wide-Column & Key-Value Databases
SRH Hochschule Heidelberg · Data Engineering 1

Covers:
  • Wide-column data model: keyspace, table, partition key, clustering key
  • Query-driven schema design (partition = query unit)
  • CQL CRUD: CREATE KEYSPACE, CREATE TABLE, INSERT, SELECT
  • Tunable consistency levels (ONE vs QUORUM)
  • ALLOW FILTERING anti-pattern
  • Time-series data pattern (partition by sensor+date, cluster by time)

Scenario: Smart City Sensor History
  Cassandra stores the *full history* of all sensor readings.
  Unlike Redis (latest reading only), Cassandra persists everything.
  Query: "Give me all readings for sensor HD-001 on 2024-10-01"

Run:  bash lab.sh cassandra_lab.py
"""
from cassandra.cluster import Cluster
from cassandra import ConsistencyLevel
from cassandra.query import SimpleStatement
from datetime import datetime, timezone

SEP  = "=" * 62
sep2 = "-" * 62

KEYSPACE = "smart_city"

def main():
    print(SEP)
    print("Cassandra Lab — Smart City Sensor History")
    print("Lecture 12: Wide-Column Databases · CQL · Partitioning")
    print(SEP)

    cluster = Cluster(['localhost'], port=9042, connect_timeout=20)
    try:
        session = cluster.connect()
        print("\n[OK] Connected to Cassandra on localhost:9042\n")
    except Exception as e:
        print(f"\n[ERR] Cannot connect to Cassandra: {e}")
        print("      Wait for Cassandra to fully start (can take 40 s after container start)")
        print("      Check: docker exec cass-lab nodetool status   # wait for UN")
        raise SystemExit(1)

    # ── A. Keyspace ────────────────────────────────────────────────────────────
    print("\n--- A. CREATE KEYSPACE: Cassandra's equivalent of a database ---")
    print("   SimpleStrategy: RF=1 (single-node lab — no replication)")
    print("   Production: NetworkTopologyStrategy with RF=3")

    session.execute(f"""
        CREATE KEYSPACE IF NOT EXISTS {KEYSPACE}
        WITH replication = {{'class': 'SimpleStrategy', 'replication_factor': 1}}
    """)
    session.set_keyspace(KEYSPACE)
    print(f"  Keyspace '{KEYSPACE}' ready")

    # ── B. CREATE TABLE with query-driven design ───────────────────────────────
    print("\n--- B. CREATE TABLE: Partition key drives data distribution ---")
    print("   Query we need to serve: 'Give me all readings for sensor X on date Y'")
    print("   → Partition key = (sensor_id, date):  all data for one sensor-day")
    print("     is stored on the SAME node — zero cross-node reads")
    print("   → Clustering key = reading_time DESC:  newest reading returned first")
    print("   This is the most important design decision in Cassandra!")

    session.execute(f"""
        CREATE TABLE IF NOT EXISTS sensor_readings (
            sensor_id    text,
            date         date,
            reading_time timestamp,
            location     text,
            temp_c       float,
            humidity     float,
            PRIMARY KEY  ((sensor_id, date), reading_time)
        ) WITH CLUSTERING ORDER BY (reading_time DESC)
    """)
    print("  Table 'sensor_readings' created")

    # ── C. INSERT readings ────────────────────────────────────────────────────
    print("\n--- C. INSERT: Cassandra writes are always appends (LSM-Tree) ---")
    print("   No UPDATE in the RDBMS sense — Cassandra writes a new cell with")
    print("   a later timestamp; compaction later removes the older version")

    readings = [
        ("HD-001", "2024-10-01", datetime(2024, 10, 1, 14, 30, tzinfo=timezone.utc), "Marktplatz",          22.5, 65.0),
        ("HD-001", "2024-10-01", datetime(2024, 10, 1, 15,  0, tzinfo=timezone.utc), "Marktplatz",          23.1, 63.0),
        ("HD-001", "2024-10-01", datetime(2024, 10, 1, 15, 30, tzinfo=timezone.utc), "Marktplatz",          23.8, 61.0),
        ("HD-002", "2024-10-01", datetime(2024, 10, 1, 14, 31, tzinfo=timezone.utc), "Bismarckplatz",       21.0, 70.0),
        ("HD-002", "2024-10-01", datetime(2024, 10, 1, 15,  1, tzinfo=timezone.utc), "Bismarckplatz",       21.5, 69.0),
        ("HD-003", "2024-10-01", datetime(2024, 10, 1, 14, 32, tzinfo=timezone.utc), "Heidelberger Schloss",24.1, 58.0),
        ("HD-001", "2024-10-02", datetime(2024, 10, 2,  9,  0, tzinfo=timezone.utc), "Marktplatz",          19.2, 72.0),
        ("HD-001", "2024-10-02", datetime(2024, 10, 2, 10,  0, tzinfo=timezone.utc), "Marktplatz",          20.0, 70.0),
    ]

    insert_stmt = session.prepare("""
        INSERT INTO sensor_readings
            (sensor_id, date, reading_time, location, temp_c, humidity)
        VALUES (?, ?, ?, ?, ?, ?)
    """)
    for row in readings:
        session.execute(insert_stmt, row)

    print(f"  Inserted {len(readings)} readings across sensors HD-001, HD-002, HD-003")

    # ── D. SELECT — the partition-aligned query ────────────────────────────────
    print("\n--- D. SELECT: Query aligned to partition key (fast — no ALLOW FILTERING) ---")
    print("   We provide BOTH partition key columns → Cassandra reads ONE partition")

    stmt = SimpleStatement(
        "SELECT reading_time, temp_c, humidity FROM sensor_readings "
        "WHERE sensor_id = 'HD-001' AND date = '2024-10-01'",
        consistency_level=ConsistencyLevel.ONE
    )
    rows = list(session.execute(stmt))
    print(f"\n  Readings for HD-001 on 2024-10-01 (newest first, CLUSTERING ORDER DESC):")
    print(f"  {'reading_time':<30}  {'temp_c':>8}  {'humidity':>10}")
    print(f"  {'-'*30}  {'-'*8}  {'-'*10}")
    for row in rows:
        print(f"  {str(row.reading_time):<30}  {row.temp_c:>8.1f}  {row.humidity:>10.1f}")

    # Clustering key range query
    stmt2 = session.prepare(
        "SELECT reading_time, temp_c FROM sensor_readings "
        "WHERE sensor_id = ? AND date = ? AND reading_time >= ? AND reading_time <= ?"
    )
    t_start = datetime(2024, 10, 1, 14, 0, tzinfo=timezone.utc)
    t_end   = datetime(2024, 10, 1, 15, 0, tzinfo=timezone.utc)
    rows2 = list(session.execute(stmt2, ("HD-001", "2024-10-01", t_start, t_end)))
    print(f"\n  Range query (14:00–15:00 only): {len(rows2)} row(s)")
    for row in rows2:
        print(f"    {row.reading_time}  →  {row.temp_c} °C")

    # ── E. ALLOW FILTERING — anti-pattern ─────────────────────────────────────
    print("\n--- E. ALLOW FILTERING — the anti-pattern to understand ---")
    print("   What if we query WITHOUT the partition key?")
    print("   e.g. 'Find all sensors with temp_c > 23'")
    print("   Cassandra must scan EVERY partition on EVERY node — full cluster scan!")
    print("   This is FORBIDDEN in production (and disabled by default).")
    print()

    try:
        bad_rows = list(session.execute(
            "SELECT sensor_id, temp_c FROM sensor_readings WHERE temp_c > 23"
        ))
        print(f"  Surprisingly allowed? Got {len(bad_rows)} rows (not expected)")
    except Exception as e:
        print(f"  [Expected error] Cassandra refused: {type(e).__name__}")
        print("  → Cassandra correctly refuses queries without a partition key.")
        print("  → To force it (never in production): add ALLOW FILTERING at the end.")
        print("  → Correct fix: redesign the table or add a secondary index.")

    # Demonstrate ALLOW FILTERING (explicitly with warning)
    print("\n  Using ALLOW FILTERING (demo only — never in production):")
    try:
        rows_af = list(session.execute(
            "SELECT sensor_id, temp_c FROM sensor_readings WHERE temp_c > 23 ALLOW FILTERING"
        ))
        print(f"  Found {len(rows_af)} reading(s) with temp_c > 23:")
        for row in rows_af:
            print(f"    {row.sensor_id}  →  {row.temp_c} °C")
        print("  WARNING: This scanned ALL partitions. At scale = very slow + expensive.")
    except Exception as e:
        print(f"  Error: {e}")

    # ── F. Consistency levels ─────────────────────────────────────────────────
    print("\n--- F. Consistency Levels: ONE vs QUORUM ---")
    print("   With RF=1 (single node) the difference isn't visible here.")
    print("   In a production cluster (RF=3):")
    print("     ONE     → fastest, 1 node must respond (may be slightly stale)")
    print("     QUORUM  → 2 of 3 nodes respond (strong consistency)")
    print("     ALL     → all 3 nodes respond (strongest, but unavailable if 1 node down)")
    print("   Rule: W + R > RF  guarantees strong consistency")
    print("     e.g. W=QUORUM(2) + R=QUORUM(2) > RF(3)  → always reads latest write")

    cluster.shutdown()

    print(f"\n{SEP}")
    print("Cassandra Lab Complete")
    print(SEP)
    print("  ✓ Keyspace & table creation (wide-column model)")
    print("  ✓ Partition key = (sensor_id, date) — query-driven design")
    print("  ✓ Clustering ORDER BY DESC — newest readings first")
    print("  ✓ INSERT via prepared statement — LSM-Tree appends")
    print("  ✓ SELECT with range on clustering key — efficient")
    print("  ✓ ALLOW FILTERING — understood the anti-pattern")
    print("  ✓ Consistency levels — ONE vs QUORUM trade-off")
    print(f"\n  Next: bash lab.sh neo4j_lab.py")

if __name__ == "__main__":
    main()
PYEOF
ok "cassandra_lab.py written"

# ── neo4j_lab.py ──────────────────────────────────────────────────────────────
cat > neo4j_lab.py << 'PYEOF'
"""
neo4j_lab.py — Neo4j Graph Database Lab (Lecture 12, Section 5)

Lecture 12 — Wide-Column & Key-Value Databases
SRH Hochschule Heidelberg · Data Engineering 1

Covers:
  • Labeled Property Graph model: nodes, relationships, properties
  • Neo4j's index-free adjacency — why graph traversal is O(depth) not O(n)
  • Cypher: CREATE, MATCH, RETURN, WHERE, shortestPath()
  • Variable-length path matching (*1..3)
  • Use cases: social networks, recommendation engines, fraud detection

Scenario: Researcher Collaboration Network at SRH
  Model researchers, departments, and published papers as a graph.
  Find collaboration paths, most connected researchers, and co-authorship.

Run:  bash lab.sh neo4j_lab.py
"""
from neo4j import GraphDatabase

SEP  = "=" * 62
sep2 = "-" * 62

URI  = "bolt://localhost:7687"
AUTH = ("neo4j", "password123")

def main():
    print(SEP)
    print("Neo4j Lab — Researcher Collaboration Graph")
    print("Lecture 12: Graph Databases · Cypher · Index-free adjacency")
    print(SEP)

    driver = GraphDatabase.driver(URI, auth=AUTH)

    try:
        driver.verify_connectivity()
        print("\n[OK] Connected to Neo4j on bolt://localhost:7687\n")
    except Exception as e:
        print(f"\n[ERR] Cannot connect to Neo4j: {e}")
        print("      Start container:  docker run -d --name neo4j-lab \\")
        print("        -p 7474:7474 -p 7687:7687 -e NEO4J_AUTH=neo4j/password123 neo4j:5")
        raise SystemExit(1)

    with driver.session() as session:

        # Clean up previous run
        session.run("MATCH (n) DETACH DELETE n")
        print("  Cleared existing graph data\n")

        # ── A. Create nodes ────────────────────────────────────────────────────
        print("--- A. CREATE: Build the graph — nodes first ---")
        print("   Lecture: Nodes are entities. Labels classify them (like types).")
        print("   Properties are key-value pairs attached to nodes or relationships.")

        session.run("""
            CREATE (alice:Researcher  {name:'Alice Weber',   field:'Data Engineering', h_index:12})
            CREATE (bob:Researcher    {name:'Bob Müller',    field:'Machine Learning',  h_index:8})
            CREATE (carol:Researcher  {name:'Carol Schmidt', field:'Databases',          h_index:15})
            CREATE (david:Researcher  {name:'David Bauer',   field:'Cloud Computing',    h_index:6})
            CREATE (eva:Researcher    {name:'Eva Fischer',   field:'Data Engineering',   h_index:10})
            CREATE (cs:Department     {name:'Computer Science',  location:'Building A'})
            CREATE (math:Department   {name:'Applied Math',      location:'Building B'})
            CREATE (p1:Paper {title:'Cassandra at Scale',    year:2023, citations:45})
            CREATE (p2:Paper {title:'Graph DBs for Fraud',   year:2022, citations:30})
            CREATE (p3:Paper {title:'Redis in Production',   year:2024, citations:12})
        """)
        print("  Created 5 Researcher + 2 Department + 3 Paper nodes")

        # ── B. Create relationships ────────────────────────────────────────────
        print("\n--- B. CREATE relationships: the edges of the graph ---")
        print("   Lecture: Index-free adjacency — each node stores pointers to")
        print("   its neighbours directly. Traversal follows physical pointers,")
        print("   not a JOIN across a table. Speed = O(depth), not O(n).")

        session.run("""
            MATCH (alice:Researcher {name:'Alice Weber'}),
                  (bob:Researcher   {name:'Bob Müller'}),
                  (carol:Researcher {name:'Carol Schmidt'}),
                  (david:Researcher {name:'David Bauer'}),
                  (eva:Researcher   {name:'Eva Fischer'}),
                  (cs:Department    {name:'Computer Science'}),
                  (math:Department  {name:'Applied Math'}),
                  (p1:Paper         {title:'Cassandra at Scale'}),
                  (p2:Paper         {title:'Graph DBs for Fraud'}),
                  (p3:Paper         {title:'Redis in Production'})
            CREATE (alice)-[:WORKS_IN]->(cs)
            CREATE (bob)-[:WORKS_IN]->(cs)
            CREATE (carol)-[:WORKS_IN]->(cs)
            CREATE (david)-[:WORKS_IN]->(math)
            CREATE (eva)-[:WORKS_IN]->(cs)
            CREATE (alice)-[:COLLABORATED_WITH {project:'SmartCity',   year:2023}]->(bob)
            CREATE (alice)-[:COLLABORATED_WITH {project:'BigData2024', year:2024}]->(carol)
            CREATE (bob)-[:COLLABORATED_WITH   {project:'MLPipeline',  year:2022}]->(david)
            CREATE (carol)-[:COLLABORATED_WITH {project:'BigData2024', year:2024}]->(eva)
            CREATE (alice)-[:AUTHORED]->(p1)
            CREATE (carol)-[:AUTHORED]->(p1)
            CREATE (carol)-[:AUTHORED]->(p2)
            CREATE (alice)-[:AUTHORED]->(p3)
            CREATE (eva)-[:AUTHORED]->(p3)
            CREATE (p3)-[:CITES]->(p1)
            CREATE (p2)-[:CITES]->(p1)
        """)
        print("  Created 16 relationships: WORKS_IN, COLLABORATED_WITH, AUTHORED, CITES")

        # ── C. Direct collaborators of Alice ──────────────────────────────────
        print("\n--- C. MATCH: Who has Alice collaborated with? ---")
        print("   Cypher pattern:  (alice)-[:COLLABORATED_WITH]-(colleague)")
        print("   Note: no direction arrow → matches both directions")

        result = session.run("""
            MATCH (alice:Researcher {name:'Alice Weber'})-[r:COLLABORATED_WITH]-(colleague)
            RETURN alice.name AS from, r.project AS project, r.year AS year,
                   colleague.name AS to, colleague.field AS field
            ORDER BY r.year
        """)
        rows = result.data()
        print(f"\n  Alice's direct collaborations ({len(rows)}):")
        for row in rows:
            print(f"    {row['from']} ──[{row['project']}, {row['year']}]──► {row['to']} ({row['field']})")

        # ── D. 2-hop paths ────────────────────────────────────────────────────
        print("\n--- D. Variable-length path: researchers 2 hops from Alice ---")
        print("   Cypher: [:COLLABORATED_WITH*2]  — exactly 2 hops")
        print("   Lecture: This is where graph DBs shine vs relational DBs.")
        print("   In SQL, 2-hop = self-JOIN × self-JOIN. At depth 6 (six degrees)?")
        print("   Graph traverses physical pointers; SQL re-scans the whole table.")

        result = session.run("""
            MATCH (alice:Researcher {name:'Alice Weber'})-[:COLLABORATED_WITH*2]-(distant)
            WHERE distant.name <> 'Alice Weber'
            RETURN DISTINCT distant.name AS name, distant.field AS field
        """)
        rows = result.data()
        print(f"\n  Researchers reachable via 2 hops from Alice ({len(rows)}):")
        for row in rows:
            print(f"    {row['name']}  ({row['field']})")

        # ── E. Shortest path ──────────────────────────────────────────────────
        print("\n--- E. shortestPath: Collaboration chain between Alice and David ---")

        result = session.run("""
            MATCH p = shortestPath(
                (a:Researcher {name:'Alice Weber'})-[:COLLABORATED_WITH*]-(b:Researcher {name:'David Bauer'})
            )
            RETURN [n IN nodes(p) | n.name] AS path, length(p) AS hops
        """)
        row = result.single()
        if row:
            print(f"\n  Shortest path: {' → '.join(row['path'])}")
            print(f"  Hops: {row['hops']}")
        else:
            print("  No path found")

        # ── F. Most influential researcher ────────────────────────────────────
        print("\n--- F. AGGREGATION: Most connected researcher ---")
        print("   COUNT(collaborator) per researcher — like degree centrality")

        result = session.run("""
            MATCH (r:Researcher)-[:COLLABORATED_WITH]-(other)
            RETURN r.name AS name, r.field AS field,
                   count(other) AS collaborations
            ORDER BY collaborations DESC
        """)
        rows = result.data()
        print(f"\n  Researcher collaboration degree:")
        for row in rows:
            bar = "█" * row['collaborations']
            print(f"    {row['name']:<18}  {bar}  ({row['collaborations']} collaborations)")

        # ── G. Papers with most co-authors ────────────────────────────────────
        print("\n--- G. Co-authorship: Papers and their authors ---")

        result = session.run("""
            MATCH (r:Researcher)-[:AUTHORED]->(p:Paper)
            RETURN p.title AS title, p.year AS year,
                   count(r) AS num_authors, collect(r.name) AS authors
            ORDER BY num_authors DESC
        """)
        rows = result.data()
        print(f"\n  Papers by number of co-authors:")
        for row in rows:
            print(f"    '{row['title']}' ({row['year']})")
            print(f"      {row['num_authors']} author(s): {', '.join(row['authors'])}")

        # ── H. Citation graph ─────────────────────────────────────────────────
        print("\n--- H. Citation network: What does 'Cassandra at Scale' cite? ---")
        print("   (Traversing the CITES relationship — a directed edge)")

        result = session.run("""
            MATCH (p:Paper)-[:CITES]->(cited:Paper)
            RETURN p.title AS paper, cited.title AS cites
            ORDER BY p.title
        """)
        rows = result.data()
        for row in rows:
            print(f"    '{row['paper']}'  ──[CITES]──►  '{row['cites']}'")

    driver.close()

    print(f"\n{SEP}")
    print("Neo4j Lab Complete")
    print(SEP)
    print("  ✓ Created Labeled Property Graph (nodes + relationships)")
    print("  ✓ MATCH patterns — traversal without JOINs")
    print("  ✓ Variable-length path [:COLLABORATED_WITH*2]")
    print("  ✓ shortestPath() across the graph")
    print("  ✓ Aggregation (count, collect) — analytics on the graph")
    print("  ✓ Directed relationships — citation network")
    print(f"\n  Tip: open http://localhost:7474 to visualise the graph in the browser!")
    print(f"       Login: neo4j / password123")
    print(f"\n  Next: bash lab.sh wide_column_lab.py   (full deliverable)")

if __name__ == "__main__":
    main()
PYEOF
ok "neo4j_lab.py written"

# ── wide_column_lab.py ────────────────────────────────────────────────────────
cat > wide_column_lab.py << 'PYEOF'
"""
wide_column_lab.py — Full Lecture 12 Lab Deliverable

Lecture 12 — Wide-Column & Key-Value Databases
SRH Hochschule Heidelberg · Data Engineering 1

Demonstrates all three database types from Lecture 12 end-to-end:
  1. Redis      — Key-Value / data-structure store (in-memory caching)
  2. Cassandra  — Wide-column store (time-series history)
  3. Neo4j      — Graph database (collaboration network)

Lecture topics covered:
  Lecture 12, Section 2: Key-Value Stores → Redis
  Lecture 12, Section 3: Wide-Column Databases → Cassandra
  Lecture 12, Section 5: Graph Databases → Neo4j

Run:  bash lab.sh wide_column_lab.py
"""

BIG_SEP = "═" * 62

def section(title):
    print(f"\n{BIG_SEP}")
    print(f"  {title}")
    print(BIG_SEP)

print(BIG_SEP)
print("  SRH Data Engineering 1 — Lecture 12 Lab Deliverable")
print("  Wide-Column & Key-Value Databases")
print("  Redis · Cassandra · Neo4j")
print(BIG_SEP)

# ── 1. Redis Lab ──────────────────────────────────────────────────────────────
section("PART 1 — Redis: Key-Value Store & Data Structures")
try:
    import redis_lab
    redis_lab.main()
except Exception as e:
    print(f"[ERR] Redis lab failed: {e}")
    print("      Make sure redis-lab container is running.")

# ── 2. Cassandra Lab ──────────────────────────────────────────────────────────
section("PART 2 — Cassandra: Wide-Column Time-Series Store")
try:
    import cassandra_lab
    cassandra_lab.main()
except Exception as e:
    print(f"[ERR] Cassandra lab failed: {e}")
    print("      Make sure cass-lab container is running and fully started.")

# ── 3. Neo4j Lab ──────────────────────────────────────────────────────────────
section("PART 3 — Neo4j: Graph Database")
try:
    import neo4j_lab
    neo4j_lab.main()
except Exception as e:
    print(f"[ERR] Neo4j lab failed: {e}")
    print("      Make sure neo4j-lab container is running.")

# ── Summary ───────────────────────────────────────────────────────────────────
print(f"\n{BIG_SEP}")
print("  LECTURE 12 LAB — COMPLETE SUMMARY")
print(BIG_SEP)
print("""
  DATABASE TYPE     TOOL         USE CASE IN THIS LAB
  ──────────────────────────────────────────────────────
  Key-Value         Redis        Latest sensor reading cache (sub-ms reads)
                                 TTL-based expiry · Sorted set rankings
                                 Atomic INCR counters

  Wide-Column       Cassandra    Full sensor history (time-series)
                                 Partition key = (sensor_id, date)
                                 Clustering ORDER BY time DESC
                                 ALLOW FILTERING anti-pattern

  Graph             Neo4j        Researcher collaboration network
                                 Index-free adjacency traversal
                                 shortestPath · variable-length paths

  KEY INSIGHT:
    No single database type fits all workloads.
    A production system often uses ALL THREE simultaneously:
    Redis for speed (cache layer), Cassandra for scale (write-heavy history),
    Neo4j for relationships (graph queries impossible in SQL at scale).
""")
print(BIG_SEP)
PYEOF
ok "wide_column_lab.py written"

# ── lab.sh helper ─────────────────────────────────────────────────────────────
cat > "$LAB/lab.sh" << SHEOF
#!/usr/bin/env bash
# Run any lab Python script with the venv automatically activated
# Usage:  bash lab.sh <script.py>
# Example: bash lab.sh redis_lab.py
set -e
source "$LAB/venv/bin/activate"
python3 "\$1"
SHEOF
chmod +x "$LAB/lab.sh"
ok "lab.sh helper script created"

# ═════════════════════════════════════════════════════════════════════════════
# 9. Pre-flight check
# ═════════════════════════════════════════════════════════════════════════════
banner "Running pre-flight check"
python3 check_setup.py

# ══ Done ══════════════════════════════════════════════════════════════════════
echo ""
echo -e "${G}╔══════════════════════════════════════════════════════════════╗${N}"
echo -e "${G}║   SRH — Lecture 12 Lab environment ready!                  ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Activate environment (once per terminal session):         ║${N}"
echo -e "${G}║     source ~/wide-column-lab/venv/bin/activate              ║${N}"
echo -e "${G}║     cd ~/wide-column-lab                                    ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Verify everything is working:                             ║${N}"
echo -e "${G}║     bash lab.sh check_setup.py                              ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Run individual labs:                                      ║${N}"
echo -e "${G}║     bash lab.sh redis_lab.py       # Redis (KV store)       ║${N}"
echo -e "${G}║     bash lab.sh cassandra_lab.py   # Cassandra (wide-col)   ║${N}"
echo -e "${G}║     bash lab.sh neo4j_lab.py       # Neo4j (graph DB)       ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Full deliverable (run all three in sequence):             ║${N}"
echo -e "${G}║     bash lab.sh wide_column_lab.py                          ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Neo4j browser UI (optional visual exploration):           ║${N}"
echo -e "${G}║     Open http://localhost:7474  (neo4j / password123)       ║${N}"
echo -e "${G}╚══════════════════════════════════════════════════════════════╝${N}"
echo ""
