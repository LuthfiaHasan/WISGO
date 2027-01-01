package modules_test

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"fmt"
	"io"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/community"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/destination"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/itinerary"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/scenes360"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/spatial"
)

type stubResult struct {
	cols []string
	rows [][]driver.Value
}

type queryResponder func(query string) stubResult

type countingState struct {
	mu           sync.Mutex
	queries      []string
	openRows     int64
	maxOpenRows  int64
	responder    queryResponder
}

func (s *countingState) recordQuery(q string) stubResult {
	s.mu.Lock()
	s.queries = append(s.queries, q)
	resp := s.responder
	s.mu.Unlock()

	cur := atomic.AddInt64(&s.openRows, 1)
	for {
		prev := atomic.LoadInt64(&s.maxOpenRows)
		if cur <= prev || atomic.CompareAndSwapInt64(&s.maxOpenRows, prev, cur) {
			break
		}
	}
	return resp(q)
}

func (s *countingState) closeRow() {
	atomic.AddInt64(&s.openRows, -1)
}

func (s *countingState) count() int {
	s.mu.Lock()
	defer s.mu.Unlock()
	return len(s.queries)
}

func (s *countingState) maxConcurrentCursors() int64 {
	return atomic.LoadInt64(&s.maxOpenRows)
}

type countingDriver struct {
	mu     sync.Mutex
	states map[string]*countingState
}

var (
	sharedDriverOnce sync.Once
	sharedDriver     = &countingDriver{states: make(map[string]*countingState)}
	dsnCounter       int64
)

func openCountingDB(t *testing.T, responder queryResponder) (*sql.DB, *countingState) {
	t.Helper()
	sharedDriverOnce.Do(func() {
		sql.Register("wisgo_nplus1_counter", sharedDriver)
	})

	dsn := fmt.Sprintf("dsn-%d", atomic.AddInt64(&dsnCounter, 1))
	st := &countingState{responder: responder}
	sharedDriver.mu.Lock()
	sharedDriver.states[dsn] = st
	sharedDriver.mu.Unlock()

	db, err := sql.Open("wisgo_nplus1_counter", dsn)
	if err != nil {
		t.Fatalf("gagal membuka counting DB: %v", err)
	}
	t.Cleanup(func() {
		_ = db.Close()
		sharedDriver.mu.Lock()
		delete(sharedDriver.states, dsn)
		sharedDriver.mu.Unlock()
	})
	return db, st
}

func (d *countingDriver) Open(dsn string) (driver.Conn, error) {
	d.mu.Lock()
	st := d.states[dsn]
	d.mu.Unlock()
	return &countingConn{state: st}, nil
}

type countingConn struct {
	state *countingState
}

func (c *countingConn) Prepare(query string) (driver.Stmt, error) { return nil, driver.ErrSkip }
func (c *countingConn) Close() error                              { return nil }
func (c *countingConn) Begin() (driver.Tx, error)                 { return nil, driver.ErrSkip }

func (c *countingConn) QueryContext(_ context.Context, query string, _ []driver.NamedValue) (driver.Rows, error) {
	res := c.state.recordQuery(query)
	return &countingRows{
		state: c.state,
		cols:  res.cols,
		rows:  res.rows,
	}, nil
}

type countingRows struct {
	state  *countingState
	cols   []string
	rows   [][]driver.Value
	idx    int
	closed bool
}

func (r *countingRows) Columns() []string { return r.cols }
func (r *countingRows) Close() error {
	if !r.closed {
		r.closed = true
		r.state.closeRow()
	}
	return nil
}
func (r *countingRows) Next(dest []driver.Value) error {
	if r.idx >= len(r.rows) {
		return io.EOF
	}
	copy(dest, r.rows[r.idx])
	r.idx++
	return nil
}

func TestNoNPlus1_DestinationFindAllWithSpatial(t *testing.T) {
	const N = 10
	now := time.Now()

	db, st := openCountingDB(t, func(query string) stubResult {
		q := strings.ToLower(query)
		switch {
		case strings.Contains(q, "from destinations"):
			if strings.Contains(q, "verified_at") {
				rows := make([][]driver.Value, 0, N)
				for i := 1; i <= N; i++ {
					id := fmt.Sprintf("dest-%03d", i)
					rows = append(rows, []driver.Value{
						id, fmt.Sprintf("slug-%d", i), fmt.Sprintf("Wisata %d", i),
						"cat-alam-geopark", "Alam & Geopark", "Kab. Lima Puluh Kota", "Deskripsi",
						-0.10 - float64(i)*0.01, 100.67 + float64(i)*0.01, int64(500), "https://img", "Lancar",
						float64(10 + i), int64(25), int64(10000), false, "verified",
						now, nil, "", "", "", "",
						false, int64(200), int64(50),
						fmt.Sprintf("QR-%03d", i), "08:00-17:00", now, now,
					})
				}
				return stubResult{cols: make([]string, 30), rows: rows}
			}
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				id := fmt.Sprintf("dest-%03d", i)
				rows = append(rows, []driver.Value{
					id, fmt.Sprintf("slug-%d", i), fmt.Sprintf("Wisata %d", i),
					"cat-alam-geopark", "Alam & Geopark", "Kab. Lima Puluh Kota", "Deskripsi",
					-0.10 - float64(i)*0.01, 100.67 + float64(i)*0.01, int64(500), "https://img", "Lancar",
					float64(10 + i), int64(25), int64(10000), false, "verified",
					fmt.Sprintf("QR-%03d", i), "08:00-17:00", now, now,
				})
			}
			return stubResult{cols: make([]string, 21), rows: rows}

		case strings.Contains(q, "from indikator_medan"):
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				id := fmt.Sprintf("dest-%03d", i)
				rows = append(rows, []driver.Value{
					fmt.Sprintf("med-%03d", i), id, "Bus Besar", "Mudah", "4G Kuat", "Parkir, Toilet", "Opsional",
					"Akses beraspal mulus", []byte(`["Parkir Luas","Musholla"]`),
				})
			}
			return stubResult{cols: make([]string, 9), rows: rows}

		case strings.Contains(q, "from aturan_destinasi"):
			rows := make([][]driver.Value, 0, N*2)
			for i := 1; i <= N; i++ {
				id := fmt.Sprintf("dest-%03d", i)
				rows = append(rows,
					[]driver.Value{fmt.Sprintf("tip-%d-1", i), id, "cat_rul_alam", "Jaga Kebersihan", "Bawa sampah kembali"},
					[]driver.Value{fmt.Sprintf("tip-%d-2", i), id, "cat_rul_alam", "Patuhi Jam Buka", "Tutup pukul 17.00"},
				)
			}
			return stubResult{cols: make([]string, 5), rows: rows}

		case strings.Contains(q, "from official_tariffs"):
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				id := fmt.Sprintf("dest-%03d", i)
				rows = append(rows, []driver.Value{
					fmt.Sprintf("trf-%d", i), id, "tiket", "Tiket Masuk", "Perda Resmi",
					int64(10000), int64(15000), "per orang", "Resmi Perda", "Perda No. 1",
				})
			}
			return stubResult{cols: make([]string, 10), rows: rows}

		case strings.Contains(q, "from panorama_scenes"):
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				id := fmt.Sprintf("dest-%03d", i)
				rows = append(rows, []driver.Value{
					fmt.Sprintf("sc-%d", i), id, "Aerial View", "aerial", "https://pano", "",
					"equirectangular", "", float64(0), float64(0), true,
				})
			}
			return stubResult{cols: make([]string, 11), rows: rows}

		case strings.Contains(q, "from destination_reviews"):
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				id := fmt.Sprintf("dest-%03d", i)
				rows = append(rows, []driver.Value{
					fmt.Sprintf("rev-%d", i), id, "usr-001", "Wisatawan Uji",
					int64(5), "Bagus sekali", "", "Terverifikasi", "GPS OK", true, now,
				})
			}
			return stubResult{cols: make([]string, 11), rows: rows}

		default:
			t.Fatalf("query tak terduga: %s", query)
			return stubResult{}
		}
	})

	repo := destination.NewPostgresRepository(db)
	start := time.Now()
	res := repo.FindAllWithSpatial(destination.SpatialFilterParams{})
	elapsed := time.Since(start)

	if len(res) != N {
		t.Fatalf("diharapkan %d destinasi, dapat %d", N, len(res))
	}
	for i, d := range res {
		if d.MedanIndicator == nil {
			t.Fatalf("dest[%d] MedanIndicator nil", i)
		}
		if len(d.Tips) != 2 {
			t.Fatalf("dest[%d] diharapkan 2 tips, dapat %d", i, len(d.Tips))
		}
		if len(d.Tariffs) == 0 {
			t.Fatalf("dest[%d] diharapkan minimal 1 tariff, dapat 0", i)
		}
		if len(d.Scenes360) != 1 {
			t.Fatalf("dest[%d] diharapkan 1 scene 360, dapat %d", i, len(d.Scenes360))
		}
		if len(d.Reviews) != 1 {
			t.Fatalf("dest[%d] diharapkan 1 review, dapat %d", i, len(d.Reviews))
		}
		if d.Weather == nil {
			t.Fatalf("dest[%d] Weather nil", i)
		}
	}

	// Harus O(1) = tepat 6 query (1 destinations + 5 batch ANY($1)), bukan 1 + 5*N = 51!
	if got := st.count(); got != 6 {
		t.Fatalf("N+1 terdeteksi! FindAllWithSpatial(N=%d) menjalankan %d query, diharapkan tepat 6 query", N, got)
	}
	// Cursor induk harus sudah ditutup sebelum batch query berjalan (anti pool deadlock)
	if maxC := st.maxConcurrentCursors(); maxC > 1 {
		t.Fatalf("terdeteksi %d cursor terbuka bersamaan; diharapkan <= 1", maxC)
	}
	if elapsed > 500*time.Millisecond {
		t.Fatalf("FindAllWithSpatial memblokir terlalu lama (%v); pastikan cuaca non-blocking", elapsed)
	}

	// Verifikasi FindSubmissions & FindBySubmittedUser juga cocok dengan 30 kolom scanDestinationMetaRow
	subs := repo.FindSubmissions("all")
	if len(subs) != N {
		t.Fatalf("FindSubmissions diharapkan %d destinasi (30 kolom), dapat %d", N, len(subs))
	}
	mine := repo.FindBySubmittedUser("usr-001")
	if len(mine) != N {
		t.Fatalf("FindBySubmittedUser diharapkan %d destinasi (30 kolom), dapat %d", N, len(mine))
	}
}

func TestNoNPlus1_DestinationGetCategories(t *testing.T) {
	now := time.Now()
	db, st := openCountingDB(t, func(query string) stubResult {
		q := strings.ToLower(query)
		if strings.Contains(q, "from categories") {
			return stubResult{
				cols: make([]string, 8),
				rows: [][]driver.Value{
					{"cat-alam-geopark", "alam-geopark", "Alam & Geopark", "", "", true, true, now},
					{"cat-budaya-nagari", "budaya-nagari", "Budaya & Nagari", "", "", false, true, now},
					{"cat-hidden-gem", "hidden-gem", "Hidden Gem", "", "", true, true, now},
					{"cat-religi", "religi", "Religi", "", "", false, true, now},
					{"cat-kuliner", "kuliner", "Kuliner", "", "", false, true, now},
				},
			}
		}
		return stubResult{
			cols: make([]string, 4),
			rows: [][]driver.Value{
				{"cat-alam-geopark", "Alam & Geopark", "Lembah Harau", false},
				{"cat-alam-geopark", "Alam & Geopark", "Danau Maninjau", false},
				{"cat-budaya-nagari", "Budaya & Nagari", "Istano Basa", false},
				{"", "Hidden Gem", "Sarasah Luluih", true},
				{"cat-religi", "Religi", "Masjid Raya", false},
			},
		}
	})

	repo := destination.NewPostgresRepository(db)
	cats := repo.GetCategories()

	total := 0
	for _, c := range cats {
		total += c.DestinationCount
	}
	if total != 5 {
		t.Fatalf("diharapkan total 5 destinasi di kategori, dapat %d", total)
	}
	if got := st.count(); got != 2 {
		t.Fatalf("N+1 terdeteksi! GetCategories() menjalankan %d query, diharapkan tepat 2 query O(1) (categories + count destinations)", got)
	}
}

func TestNoNPlus1_Scenes360GetByDestinationID(t *testing.T) {
	const N = 6
	db, st := openCountingDB(t, func(query string) stubResult {
		q := strings.ToLower(query)
		if strings.Contains(q, "from panorama_scenes") {
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				rows = append(rows, []driver.Value{
					fmt.Sprintf("sc-%d", i), "dest-001", fmt.Sprintf("Scene %d", i), "ground",
					"https://pano", "", "equirectangular", "", float64(0), float64(0), i == 1,
				})
			}
			return stubResult{cols: make([]string, 11), rows: rows}
		}
		if strings.Contains(q, "from panorama_hotspots") {
			rows := make([][]driver.Value, 0, N*2)
			for i := 1; i <= N; i++ {
				scID := fmt.Sprintf("sc-%d", i)
				rows = append(rows,
					[]driver.Value{fmt.Sprintf("hs-%d-1", i), scID, "info", "#2563EB", float64(0), float64(45), "Pin 1", "", "", "Info 1"},
					[]driver.Value{fmt.Sprintf("hs-%d-2", i), scID, "nav", "#10B981", float64(0), float64(90), "Pin 2", "", "", "Info 2"},
				)
			}
			return stubResult{cols: make([]string, 10), rows: rows}
		}
		t.Fatalf("query tak terduga: %s", query)
		return stubResult{}
	})

	repo := scenes360.NewPostgresRepository(db)
	scenes := repo.GetScenes360ByDestinationID("dest-001", "Lembah Harau", "Lima Puluh Kota")
	if len(scenes) != N {
		t.Fatalf("diharapkan %d scene, dapat %d", N, len(scenes))
	}
	for i, sc := range scenes {
		if len(sc.Hotspots) != 2 {
			t.Fatalf("scene[%d] diharapkan 2 hotspot, dapat %d", i, len(sc.Hotspots))
		}
	}
	if got := st.count(); got != 2 {
		t.Fatalf("N+1 terdeteksi! GetScenes360ByDestinationID(N=%d) menjalankan %d query, diharapkan tepat 2 query", N, got)
	}
	if maxC := st.maxConcurrentCursors(); maxC > 1 {
		t.Fatalf("terdeteksi %d cursor terbuka bersamaan; diharapkan <= 1", maxC)
	}
}

func TestNoNPlus1_ItineraryFindByUserID(t *testing.T) {
	const N = 5
	now := time.Now()
	db, st := openCountingDB(t, func(query string) stubResult {
		q := strings.ToLower(query)
		if strings.Contains(q, "from itineraries") {
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				rows = append(rows, []driver.Value{
					fmt.Sprintf("itin-%d", i), "usr-001", fmt.Sprintf("Trip %d", i),
					"2026-12-01", "2026-12-03", int64(3), now, now,
				})
			}
			return stubResult{cols: make([]string, 8), rows: rows}
		}
		if strings.Contains(q, "from itinerary_items") {
			rows := make([][]driver.Value, 0, N*2)
			for i := 1; i <= N; i++ {
				itID := fmt.Sprintf("itin-%d", i)
				rows = append(rows,
					[]driver.Value{fmt.Sprintf("item-%d-1", i), itID, int64(1), "08:00", "dest-001", "Pagi", ""},
					[]driver.Value{fmt.Sprintf("item-%d-2", i), itID, int64(2), "10:00", "dest-002", "Siang", ""},
				)
			}
			return stubResult{cols: make([]string, 7), rows: rows}
		}
		t.Fatalf("query tak terduga: %s", query)
		return stubResult{}
	})

	repo := itinerary.NewPostgresRepository(db)
	its, err := repo.FindByUserID("usr-001")
	if err != nil {
		t.Fatalf("FindByUserID error: %v", err)
	}
	if len(its) != N {
		t.Fatalf("diharapkan %d itinerary, dapat %d", N, len(its))
	}
	for i, it := range its {
		if len(it.Items) != 2 {
			t.Fatalf("itinerary[%d] diharapkan 2 item, dapat %d", i, len(it.Items))
		}
	}
	if got := st.count(); got != 2 {
		t.Fatalf("N+1 terdeteksi! itinerary.FindByUserID(N=%d) menjalankan %d query, diharapkan tepat 2 query", N, got)
	}
	if maxC := st.maxConcurrentCursors(); maxC > 1 {
		t.Fatalf("terdeteksi %d cursor terbuka bersamaan; diharapkan <= 1", maxC)
	}
}

func TestNoNPlus1_SpatialOptimizeTSP(t *testing.T) {
	const K = 5
	now := time.Now()
	ids := []string{"dest-001", "dest-002", "dest-003", "dest-004", "dest-005"}

	db, st := openCountingDB(t, func(query string) stubResult {
		q := strings.ToLower(query)
		if !strings.Contains(q, "from destinations") {
			t.Fatalf("OptimizeTSP tidak boleh memuat relasi berat! query tak terduga: %s", query)
		}
		rows := make([][]driver.Value, 0, K)
		for i, id := range ids {
			rows = append(rows, []driver.Value{
				id, fmt.Sprintf("slug-%d", i+1), fmt.Sprintf("Dest %d", i+1),
				"cat-alam-geopark", "Alam & Geopark", "Sumatera Barat", "Desc",
				-0.90 + float64(i)*0.15, 100.40 + float64(i)*0.08, int64(300), "https://img", "Lancar",
				float64(20), int64(30), int64(10000), false, "verified",
				fmt.Sprintf("QR-%d", i+1), "08:00-17:00", now, now,
			})
		}
		return stubResult{cols: make([]string, 21), rows: rows}
	})

	destRepo := destination.NewPostgresRepository(db)
	spatialRepo := spatial.NewRepository()
	svc := spatial.NewService(spatialRepo, destRepo)

	resp, err := svc.OptimizeTSP(spatial.OptimizeTSPRequest{
		StartLat:       -0.9471,
		StartLng:       100.4172,
		DestinationIDs: ids,
	})
	if err != nil {
		t.Fatalf("OptimizeTSP error: %v", err)
	}
	if len(resp.Waypoints) != K {
		t.Fatalf("diharapkan %d waypoint, dapat %d", K, len(resp.Waypoints))
	}
	if got := st.count(); got != 1 {
		t.Fatalf("N+1 terdeteksi! OptimizeTSP(K=%d) menjalankan %d query, diharapkan tepat 1 query", K, got)
	}
}

func TestNoNPlus1_CommunityListAdminOpenTripsWithKYC(t *testing.T) {
	const N = 6
	now := time.Now()
	db, st := openCountingDB(t, func(query string) stubResult {
		q := strings.ToLower(query)
		if strings.Contains(q, "from open_trips") {
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				rows = append(rows, []driver.Value{
					fmt.Sprintf("trip-%d", i), fmt.Sprintf("usr-host-%d", i), fmt.Sprintf("Open Trip %d", i),
					"dest-001", "Alam", "Padang - Harau", now,
					int64(8), int64(10), float64(250000), "6281200000001",
					"Padang", "Jl. Sudirman", -0.94, 100.41, "https://maps.google.com",
					"1 Hari", "Medium", "https://img",
					[]byte("[]"), []byte("[]"), []byte("[]"),
					"PENDING_ADMIN", "",
					fmt.Sprintf("Host %d", i), "@host", "3 tahun",
					now,
				})
			}
			return stubResult{cols: make([]string, 28), rows: rows}
		}
		if strings.Contains(q, "from open_trip_organizer_kyc") {
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				rows = append(rows, []driver.Value{
					fmt.Sprintf("usr-host-%d", i), fmt.Sprintf("Host %d", i), "6281200000001",
					"@host", "3 tahun", "LIC-001", "/api/v1/admin/community/kyc-files/ktp.jpg",
					"", "PENDING_ADMIN", "", "", nil, now, now,
				})
			}
			return stubResult{cols: make([]string, 14), rows: rows}
		}
		if strings.Contains(q, "from open_trip_participants") {
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				rows = append(rows, []driver.Value{
					fmt.Sprintf("trip-%d", i), fmt.Sprintf("usr-peserta-%d", i), fmt.Sprintf("Peserta %d", i),
					"081200000001", fmt.Sprintf("OT-BK-%d", i), fmt.Sprintf("WISGO-QR-%d", i),
					int64(1), "QRIS", float64(250000),
					"Ibu (081299998888)", "", now,
				})
			}
			return stubResult{cols: make([]string, 12), rows: rows}
		}
		if strings.Contains(q, "from open_trip_payments") {
			rows := make([][]driver.Value, 0, N)
			for i := 1; i <= N; i++ {
				rows = append(rows, []driver.Value{
					fmt.Sprintf("trip-%d", i), float64(250000), true, false,
				})
			}
			return stubResult{cols: make([]string, 4), rows: rows}
		}
		t.Fatalf("query tak terduga pada ListAdminOpenTripsWithKYC: %s", query)
		return stubResult{}
	})

	repo := community.NewPostgresRepository(db)
	items, err := repo.ListAdminOpenTripsWithKYC("PENDING_ADMIN")
	if err != nil {
		t.Fatalf("ListAdminOpenTripsWithKYC error: %v", err)
	}
	if len(items) != N {
		t.Fatalf("diharapkan %d trip moderasi, dapat %d", N, len(items))
	}
	for i, item := range items {
		if item.KYC == nil || item.KYC.UserID != item.Trip.UserID {
			t.Fatalf("item[%d] gagal mencocokkan KYC batch untuk host %s", i, item.Trip.UserID)
		}
		if item.EscrowAmountIDR != 250000 || len(item.Participants) != 1 {
			t.Fatalf("item[%d] gagal mencocokkan batch escrow/participants: escrow=%.0f participants=%d", i, item.EscrowAmountIDR, len(item.Participants))
		}
	}
	if got := st.count(); got != 4 {
		t.Fatalf("N+1 terdeteksi! ListAdminOpenTripsWithKYC(N=%d) menjalankan %d query, diharapkan tepat 4 query O(1) (trips + batch KYC + batch escrow + batch participants)", N, got)
	}
	if maxC := st.maxConcurrentCursors(); maxC > 1 {
		t.Fatalf("terdeteksi %d cursor terbuka bersamaan; diharapkan <= 1", maxC)
	}
}
