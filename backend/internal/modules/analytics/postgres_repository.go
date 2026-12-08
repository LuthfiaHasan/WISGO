package analytics

import (
	"database/sql"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

type postgresRepository struct {
	db     *sql.DB
	memory *inMemoryRepository
}

// NewPostgresRepository membuat repository analitik Dispar dengan agregasi live PostgreSQL
func NewPostgresRepository(db *sql.DB) Repository {
	return &postgresRepository{
		db:     db,
		memory: &inMemoryRepository{},
	}
}

func (r *postgresRepository) GetSummary() (models.DisparAnalyticsSummary, error) {
	return r.memory.GetSummary()
}

// GetVisitorOrigins mengagregasi asal wisatawan (Provinsi & Kab/Kota) secara live dari tabel users.
// Baris tanpa asal (kosong) dipisahkan ke unspecified_count agar tidak mencemari grafik distribusi.
func (r *postgresRepository) GetVisitorOrigins() (models.VisitorOriginsSummary, error) {
	summary := models.VisitorOriginsSummary{
		ByProvince: []models.VisitorOriginBucket{},
		ByCity:     []models.VisitorOriginBucket{},
	}
	if r.db == nil {
		return summary, nil
	}

	err := r.db.QueryRow(`
		SELECT
			COUNT(*) AS total_users,
			COUNT(*) FILTER (
				WHERE TRIM(COALESCE(origin_province_name, '')) <> ''
				   OR TRIM(COALESCE(origin_city_name, '')) <> ''
			) AS total_with_origin,
			COUNT(*) FILTER (
				WHERE TRIM(COALESCE(origin_province_id, '')) = '13'
				   OR LOWER(TRIM(COALESCE(origin_province_name, ''))) = 'sumatera barat'
			) AS sumbar_count
		FROM users;
	`).Scan(&summary.TotalRegisteredUsers, &summary.TotalWithOrigin, &summary.SumbarCount)
	if err != nil {
		return summary, err
	}

	summary.UnspecifiedCount = summary.TotalRegisteredUsers - summary.TotalWithOrigin
	if summary.UnspecifiedCount < 0 {
		summary.UnspecifiedCount = 0
	}
	summary.OutsideSumbarCount = summary.TotalWithOrigin - summary.SumbarCount
	if summary.OutsideSumbarCount < 0 {
		summary.OutsideSumbarCount = 0
	}

	provRows, err := r.db.Query(`
		SELECT
			COALESCE(origin_province_id, '') AS prov_id,
			TRIM(origin_province_name) AS prov_name,
			COUNT(*) AS total_users
		FROM users
		WHERE TRIM(COALESCE(origin_province_name, '')) <> ''
		GROUP BY COALESCE(origin_province_id, ''), TRIM(origin_province_name)
		ORDER BY total_users DESC, prov_name ASC
		LIMIT 38;
	`)
	if err != nil {
		return summary, err
	}
	defer provRows.Close()
	for provRows.Next() {
		var item models.VisitorOriginBucket
		if scanErr := provRows.Scan(&item.ID, &item.Name, &item.TotalUsers); scanErr == nil {
			summary.ByProvince = append(summary.ByProvince, item)
		}
	}

	cityRows, err := r.db.Query(`
		SELECT
			COALESCE(origin_city_id, '') AS city_id,
			TRIM(origin_city_name) AS city_name,
			COALESCE(origin_province_id, '') AS prov_id,
			TRIM(COALESCE(origin_province_name, '')) AS prov_name,
			COUNT(*) AS total_users
		FROM users
		WHERE TRIM(COALESCE(origin_city_name, '')) <> ''
		GROUP BY
			COALESCE(origin_city_id, ''),
			TRIM(origin_city_name),
			COALESCE(origin_province_id, ''),
			TRIM(COALESCE(origin_province_name, ''))
		ORDER BY total_users DESC, city_name ASC
		LIMIT 25;
	`)
	if err != nil {
		return summary, err
	}
	defer cityRows.Close()
	for cityRows.Next() {
		var item models.VisitorOriginBucket
		if scanErr := cityRows.Scan(&item.ID, &item.Name, &item.ProvinceID, &item.ProvinceName, &item.TotalUsers); scanErr == nil {
			summary.ByCity = append(summary.ByCity, item)
		}
	}

	return summary, nil
}
