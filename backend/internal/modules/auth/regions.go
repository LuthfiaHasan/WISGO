package auth

import (
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
)

// RegionProvince merepresentasikan data master provinsi standar Kemendagri/BPS
type RegionProvince struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

// RegionCity merepresentasikan data master kabupaten/kota standar Kemendagri/BPS
type RegionCity struct {
	ID         string `json:"id"`
	ProvinceID string `json:"province_id"`
	Name       string `json:"name"`
}

// 38 Provinsi Indonesia (Sumatera Barat di posisi teratas, sinkron dengan IndonesiaRegionService FE)
var indonesiaProvinces = []RegionProvince{
	{ID: "13", Name: "Sumatera Barat"},
	{ID: "11", Name: "Aceh"},
	{ID: "12", Name: "Sumatera Utara"},
	{ID: "14", Name: "Riau"},
	{ID: "15", Name: "Jambi"},
	{ID: "16", Name: "Sumatera Selatan"},
	{ID: "17", Name: "Bengkulu"},
	{ID: "18", Name: "Lampung"},
	{ID: "19", Name: "Kepulauan Bangka Belitung"},
	{ID: "21", Name: "Kepulauan Riau"},
	{ID: "31", Name: "DKI Jakarta"},
	{ID: "32", Name: "Jawa Barat"},
	{ID: "33", Name: "Jawa Tengah"},
	{ID: "34", Name: "DI Yogyakarta"},
	{ID: "35", Name: "Jawa Timur"},
	{ID: "36", Name: "Banten"},
	{ID: "51", Name: "Bali"},
	{ID: "52", Name: "Nusa Tenggara Barat"},
	{ID: "53", Name: "Nusa Tenggara Timur"},
	{ID: "61", Name: "Kalimantan Barat"},
	{ID: "62", Name: "Kalimantan Tengah"},
	{ID: "63", Name: "Kalimantan Selatan"},
	{ID: "64", Name: "Kalimantan Timur"},
	{ID: "65", Name: "Kalimantan Utara"},
	{ID: "71", Name: "Sulawesi Utara"},
	{ID: "72", Name: "Sulawesi Tengah"},
	{ID: "73", Name: "Sulawesi Selatan"},
	{ID: "74", Name: "Sulawesi Tenggara"},
	{ID: "75", Name: "Gorontalo"},
	{ID: "76", Name: "Sulawesi Barat"},
	{ID: "81", Name: "Maluku"},
	{ID: "82", Name: "Maluku Utara"},
	{ID: "91", Name: "Papua"},
	{ID: "92", Name: "Papua Barat"},
	{ID: "93", Name: "Papua Selatan"},
	{ID: "94", Name: "Papua Tengah"},
	{ID: "95", Name: "Papua Pegunungan"},
	{ID: "96", Name: "Papua Barat Daya"},
}

var indonesiaCitiesByProvince = map[string][]RegionCity{
	"13": {
		{ID: "1371", ProvinceID: "13", Name: "Kota Padang"},
		{ID: "1375", ProvinceID: "13", Name: "Kota Bukittinggi"},
		{ID: "1376", ProvinceID: "13", Name: "Kota Payakumbuh"},
		{ID: "1374", ProvinceID: "13", Name: "Kota Padang Panjang"},
		{ID: "1377", ProvinceID: "13", Name: "Kota Pariaman"},
		{ID: "1372", ProvinceID: "13", Name: "Kota Solok"},
		{ID: "1373", ProvinceID: "13", Name: "Kota Sawahlunto"},
		{ID: "1306", ProvinceID: "13", Name: "Kab. Agam"},
		{ID: "1307", ProvinceID: "13", Name: "Kab. Lima Puluh Kota"},
		{ID: "1304", ProvinceID: "13", Name: "Kab. Tanah Datar"},
		{ID: "1305", ProvinceID: "13", Name: "Kab. Padang Pariaman"},
		{ID: "1301", ProvinceID: "13", Name: "Kab. Pesisir Selatan"},
		{ID: "1302", ProvinceID: "13", Name: "Kab. Solok"},
		{ID: "1311", ProvinceID: "13", Name: "Kab. Solok Selatan"},
		{ID: "1303", ProvinceID: "13", Name: "Kab. Sijunjung"},
		{ID: "1310", ProvinceID: "13", Name: "Kab. Dharmasraya"},
		{ID: "1308", ProvinceID: "13", Name: "Kab. Pasaman"},
		{ID: "1312", ProvinceID: "13", Name: "Kab. Pasaman Barat"},
		{ID: "1309", ProvinceID: "13", Name: "Kab. Kepulauan Mentawai"},
	},
	"11": {
		{ID: "1171", ProvinceID: "11", Name: "Kota Banda Aceh"},
		{ID: "1172", ProvinceID: "11", Name: "Kota Sabang"},
		{ID: "1173", ProvinceID: "11", Name: "Kota Lhokseumawe"},
		{ID: "1174", ProvinceID: "11", Name: "Kota Langsa"},
		{ID: "1106", ProvinceID: "11", Name: "Kab. Aceh Besar"},
		{ID: "1104", ProvinceID: "11", Name: "Kab. Aceh Tengah"},
	},
	"12": {
		{ID: "1271", ProvinceID: "12", Name: "Kota Medan"},
		{ID: "1275", ProvinceID: "12", Name: "Kota Binjai"},
		{ID: "1272", ProvinceID: "12", Name: "Kota Pematangsiantar"},
		{ID: "1277", ProvinceID: "12", Name: "Kota Padangsidimpuan"},
		{ID: "1207", ProvinceID: "12", Name: "Kab. Deli Serdang"},
		{ID: "1206", ProvinceID: "12", Name: "Kab. Karo"},
		{ID: "1212", ProvinceID: "12", Name: "Kab. Toba"},
	},
	"14": {
		{ID: "1471", ProvinceID: "14", Name: "Kota Pekanbaru"},
		{ID: "1472", ProvinceID: "14", Name: "Kota Dumai"},
		{ID: "1401", ProvinceID: "14", Name: "Kab. Kampar"},
		{ID: "1408", ProvinceID: "14", Name: "Kab. Siak"},
		{ID: "1409", ProvinceID: "14", Name: "Kab. Kuantan Singingi"},
		{ID: "1403", ProvinceID: "14", Name: "Kab. Bengkalis"},
	},
	"15": {
		{ID: "1571", ProvinceID: "15", Name: "Kota Jambi"},
		{ID: "1572", ProvinceID: "15", Name: "Kota Sungai Penuh"},
		{ID: "1501", ProvinceID: "15", Name: "Kab. Kerinci"},
		{ID: "1508", ProvinceID: "15", Name: "Kab. Bungo"},
	},
	"16": {
		{ID: "1671", ProvinceID: "16", Name: "Kota Palembang"},
		{ID: "1673", ProvinceID: "16", Name: "Kota Lubuklinggau"},
		{ID: "1672", ProvinceID: "16", Name: "Kota Pagar Alam"},
		{ID: "1674", ProvinceID: "16", Name: "Kota Prabumulih"},
	},
	"17": {
		{ID: "1771", ProvinceID: "17", Name: "Kota Bengkulu"},
		{ID: "1702", ProvinceID: "17", Name: "Kab. Rejang Lebong"},
		{ID: "1706", ProvinceID: "17", Name: "Kab. Mukomuko"},
	},
	"18": {
		{ID: "1871", ProvinceID: "18", Name: "Kota Bandar Lampung"},
		{ID: "1872", ProvinceID: "18", Name: "Kota Metro"},
		{ID: "1801", ProvinceID: "18", Name: "Kab. Lampung Selatan"},
	},
	"19": {
		{ID: "1971", ProvinceID: "19", Name: "Kota Pangkal Pinang"},
		{ID: "1902", ProvinceID: "19", Name: "Kab. Belitung"},
	},
	"21": {
		{ID: "2171", ProvinceID: "21", Name: "Kota Batam"},
		{ID: "2172", ProvinceID: "21", Name: "Kota Tanjung Pinang"},
		{ID: "2101", ProvinceID: "21", Name: "Kab. Bintan"},
	},
	"31": {
		{ID: "3171", ProvinceID: "31", Name: "Kota Jakarta Pusat"},
		{ID: "3172", ProvinceID: "31", Name: "Kota Jakarta Utara"},
		{ID: "3173", ProvinceID: "31", Name: "Kota Jakarta Barat"},
		{ID: "3174", ProvinceID: "31", Name: "Kota Jakarta Selatan"},
		{ID: "3175", ProvinceID: "31", Name: "Kota Jakarta Timur"},
		{ID: "3101", ProvinceID: "31", Name: "Kab. Kepulauan Seribu"},
	},
	"32": {
		{ID: "3273", ProvinceID: "32", Name: "Kota Bandung"},
		{ID: "3271", ProvinceID: "32", Name: "Kota Bogor"},
		{ID: "3276", ProvinceID: "32", Name: "Kota Depok"},
		{ID: "3275", ProvinceID: "32", Name: "Kota Bekasi"},
		{ID: "3274", ProvinceID: "32", Name: "Kota Cirebon"},
		{ID: "3278", ProvinceID: "32", Name: "Kota Tasikmalaya"},
		{ID: "3204", ProvinceID: "32", Name: "Kab. Bandung"},
		{ID: "3201", ProvinceID: "32", Name: "Kab. Bogor"},
	},
	"33": {
		{ID: "3374", ProvinceID: "33", Name: "Kota Semarang"},
		{ID: "3372", ProvinceID: "33", Name: "Kota Surakarta (Solo)"},
		{ID: "3371", ProvinceID: "33", Name: "Kota Magelang"},
		{ID: "3375", ProvinceID: "33", Name: "Kota Pekalongan"},
		{ID: "3302", ProvinceID: "33", Name: "Kab. Banyumas"},
	},
	"34": {
		{ID: "3471", ProvinceID: "34", Name: "Kota Yogyakarta"},
		{ID: "3404", ProvinceID: "34", Name: "Kab. Sleman"},
		{ID: "3402", ProvinceID: "34", Name: "Kab. Bantul"},
		{ID: "3403", ProvinceID: "34", Name: "Kab. Gunungkidul"},
		{ID: "3401", ProvinceID: "34", Name: "Kab. Kulon Progo"},
	},
	"35": {
		{ID: "3578", ProvinceID: "35", Name: "Kota Surabaya"},
		{ID: "3573", ProvinceID: "35", Name: "Kota Malang"},
		{ID: "3579", ProvinceID: "35", Name: "Kota Batu"},
		{ID: "3571", ProvinceID: "35", Name: "Kota Kediri"},
		{ID: "3515", ProvinceID: "35", Name: "Kab. Sidoarjo"},
		{ID: "3510", ProvinceID: "35", Name: "Kab. Banyuwangi"},
	},
	"36": {
		{ID: "3671", ProvinceID: "36", Name: "Kota Tangerang"},
		{ID: "3674", ProvinceID: "36", Name: "Kota Tangerang Selatan"},
		{ID: "3673", ProvinceID: "36", Name: "Kota Serang"},
		{ID: "3672", ProvinceID: "36", Name: "Kota Cilegon"},
	},
	"51": {
		{ID: "5171", ProvinceID: "51", Name: "Kota Denpasar"},
		{ID: "5103", ProvinceID: "51", Name: "Kab. Badung"},
		{ID: "5104", ProvinceID: "51", Name: "Kab. Gianyar"},
		{ID: "5108", ProvinceID: "51", Name: "Kab. Buleleng"},
	},
	"52": {
		{ID: "5271", ProvinceID: "52", Name: "Kota Mataram"},
		{ID: "5202", ProvinceID: "52", Name: "Kab. Lombok Tengah"},
		{ID: "5201", ProvinceID: "52", Name: "Kab. Lombok Barat"},
	},
	"53": {
		{ID: "5371", ProvinceID: "53", Name: "Kota Kupang"},
		{ID: "5315", ProvinceID: "53", Name: "Kab. Manggarai Barat (Labuan Bajo)"},
	},
	"61": {
		{ID: "6171", ProvinceID: "61", Name: "Kota Pontianak"},
		{ID: "6172", ProvinceID: "61", Name: "Kota Singkawang"},
	},
	"62": {
		{ID: "6271", ProvinceID: "62", Name: "Kota Palangka Raya"},
	},
	"63": {
		{ID: "6371", ProvinceID: "63", Name: "Kota Banjarmasin"},
		{ID: "6372", ProvinceID: "63", Name: "Kota Banjarbaru"},
	},
	"64": {
		{ID: "6472", ProvinceID: "64", Name: "Kota Samarinda"},
		{ID: "6471", ProvinceID: "64", Name: "Kota Balikpapan"},
		{ID: "6474", ProvinceID: "64", Name: "Kota Bontang"},
	},
	"65": {
		{ID: "6571", ProvinceID: "65", Name: "Kota Tarakan"},
	},
	"71": {
		{ID: "7171", ProvinceID: "71", Name: "Kota Manado"},
		{ID: "7173", ProvinceID: "71", Name: "Kota Tomohon"},
		{ID: "7172", ProvinceID: "71", Name: "Kota Bitung"},
	},
	"72": {
		{ID: "7271", ProvinceID: "72", Name: "Kota Palu"},
	},
	"73": {
		{ID: "7371", ProvinceID: "73", Name: "Kota Makassar"},
		{ID: "7372", ProvinceID: "73", Name: "Kota Parepare"},
		{ID: "7326", ProvinceID: "73", Name: "Kab. Toraja Utara"},
	},
	"74": {
		{ID: "7471", ProvinceID: "74", Name: "Kota Kendari"},
		{ID: "7472", ProvinceID: "74", Name: "Kota Baubau"},
	},
	"75": {
		{ID: "7571", ProvinceID: "75", Name: "Kota Gorontalo"},
	},
	"76": {
		{ID: "7602", ProvinceID: "76", Name: "Kab. Mamuju"},
	},
	"81": {
		{ID: "8171", ProvinceID: "81", Name: "Kota Ambon"},
	},
	"82": {
		{ID: "8271", ProvinceID: "82", Name: "Kota Ternate"},
	},
	"91": {
		{ID: "9171", ProvinceID: "91", Name: "Kota Jayapura"},
	},
	"92": {
		{ID: "9202", ProvinceID: "92", Name: "Kab. Manokwari"},
	},
	"93": {
		{ID: "9301", ProvinceID: "93", Name: "Kab. Merauke"},
	},
	"94": {
		{ID: "9401", ProvinceID: "94", Name: "Kab. Nabire"},
		{ID: "9404", ProvinceID: "94", Name: "Kab. Mimika"},
	},
	"95": {
		{ID: "9501", ProvinceID: "95", Name: "Kab. Jayawijaya"},
	},
	"96": {
		{ID: "9671", ProvinceID: "96", Name: "Kota Sorong"},
		{ID: "9605", ProvinceID: "96", Name: "Kab. Raja Ampat"},
	},
}

func findProvinceByID(id string) (RegionProvince, bool) {
	trimmed := strings.TrimSpace(id)
	for _, p := range indonesiaProvinces {
		if p.ID == trimmed {
			return p, true
		}
	}
	return RegionProvince{}, false
}

func findCityByID(provinceID, cityID string) (RegionCity, bool) {
	cid := strings.TrimSpace(cityID)
	if cid == "" {
		return RegionCity{}, false
	}
	if pid := strings.TrimSpace(provinceID); pid != "" {
		for _, c := range indonesiaCitiesByProvince[pid] {
			if c.ID == cid {
				return c, true
			}
		}
	}
	for _, list := range indonesiaCitiesByProvince {
		for _, c := range list {
			if c.ID == cid {
				return c, true
			}
		}
	}
	return RegionCity{}, false
}

func normalizeRegionToken(raw string) string {
	s := strings.ToLower(strings.TrimSpace(raw))
	for _, prefix := range []string{"kota ", "kab. ", "kabupaten "} {
		s = strings.TrimPrefix(s, prefix)
	}
	return strings.TrimSpace(s)
}

func strPtr(v string) *string {
	s := strings.TrimSpace(v)
	return &s
}

// normalizeOriginFields menyinkronkan 2 arah antara string legacy `origin`
// dan 4 field terstruktur (`origin_province_id/name`, `origin_city_id/name`)
// agar data analitik Dispar selalu konsisten & backward-compatible.
func normalizeOriginFields(req *UpdateProfileRequest) {
	hasStructured := req.OriginProvinceID != nil || req.OriginProvinceName != nil ||
		req.OriginCityID != nil || req.OriginCityName != nil

	if hasStructured {
		var provID, provName, cityID, cityName string
		if req.OriginProvinceID != nil {
			provID = strings.TrimSpace(*req.OriginProvinceID)
		}
		if req.OriginProvinceName != nil {
			provName = strings.TrimSpace(*req.OriginProvinceName)
		}
		if req.OriginCityID != nil {
			cityID = strings.TrimSpace(*req.OriginCityID)
		}
		if req.OriginCityName != nil {
			cityName = strings.TrimSpace(*req.OriginCityName)
		}

		if provID != "" && provName == "" {
			if p, ok := findProvinceByID(provID); ok {
				provName = p.Name
			}
		}
		if cityID != "" {
			if c, ok := findCityByID(provID, cityID); ok {
				if cityName == "" {
					cityName = c.Name
				}
				if provID == "" {
					provID = c.ProvinceID
					if p, ok := findProvinceByID(provID); ok && provName == "" {
						provName = p.Name
					}
				}
			}
		}

		if provID != "" {
			req.OriginProvinceID = strPtr(provID)
		}
		if provName != "" {
			req.OriginProvinceName = strPtr(provName)
		}
		if cityID != "" {
			req.OriginCityID = strPtr(cityID)
		}
		if cityName != "" {
			req.OriginCityName = strPtr(cityName)
		}
		if (req.Origin == nil || strings.TrimSpace(*req.Origin) == "") && (cityName != "" || provName != "") {
			switch {
			case cityName != "" && provName != "":
				req.Origin = strPtr(cityName + ", " + provName)
			case cityName != "":
				req.Origin = strPtr(cityName)
			default:
				req.Origin = strPtr(provName)
			}
		}
		return
	}

	// Best-effort parsing bila FE lama hanya mengirim string `origin` (misal "Kota Padang, Sumatera Barat")
	if req.Origin == nil {
		return
	}
	rawOrigin := strings.TrimSpace(*req.Origin)
	if rawOrigin == "" {
		return
	}

	parts := strings.Split(rawOrigin, ",")
	cityPart := strings.TrimSpace(parts[0])
	provPart := ""
	if len(parts) >= 2 {
		provPart = strings.TrimSpace(parts[1])
	}

	var matchedProv *RegionProvince
	if provPart != "" {
		lowerProv := strings.ToLower(provPart)
		for i := range indonesiaProvinces {
			if strings.ToLower(indonesiaProvinces[i].Name) == lowerProv {
				matchedProv = &indonesiaProvinces[i]
				break
			}
		}
	}

	var matchedCity *RegionCity
	normCity := normalizeRegionToken(cityPart)
	if normCity != "" {
		searchProvinces := []string{}
		if matchedProv != nil {
			searchProvinces = append(searchProvinces, matchedProv.ID)
		} else {
			for _, p := range indonesiaProvinces {
				searchProvinces = append(searchProvinces, p.ID)
			}
		}
		for _, pid := range searchProvinces {
			for i := range indonesiaCitiesByProvince[pid] {
				c := indonesiaCitiesByProvince[pid][i]
				if normalizeRegionToken(c.Name) == normCity {
					matchedCity = &c
					if matchedProv == nil {
						if p, ok := findProvinceByID(c.ProvinceID); ok {
							matchedProv = &p
						}
					}
					break
				}
			}
			if matchedCity != nil {
				break
			}
		}
	}

	if matchedProv != nil {
		req.OriginProvinceID = strPtr(matchedProv.ID)
		req.OriginProvinceName = strPtr(matchedProv.Name)
	} else if provPart != "" {
		req.OriginProvinceName = strPtr(provPart)
	}

	if matchedCity != nil {
		req.OriginCityID = strPtr(matchedCity.ID)
		req.OriginCityName = strPtr(matchedCity.Name)
	} else if cityPart != "" {
		req.OriginCityName = strPtr(cityPart)
	}
}

// GetRegionProvinces menangani GET /api/v1/regions/provinces
func (h *Handler) GetRegionProvinces(c *gin.Context) {
	common.Success(c, http.StatusOK, "Daftar provinsi Indonesia berhasil dimuat", indonesiaProvinces)
}

// GetRegionCities menangani GET /api/v1/regions/cities?province_id=13
func (h *Handler) GetRegionCities(c *gin.Context) {
	provinceID := strings.TrimSpace(c.Query("province_id"))
	if provinceID == "" {
		common.Error(c, http.StatusBadRequest, "Parameter query 'province_id' wajib diisi.")
		return
	}
	cities, ok := indonesiaCitiesByProvince[provinceID]
	if !ok {
		common.Error(c, http.StatusNotFound, "Kode provinsi tidak ditemukan.")
		return
	}
	common.Success(c, http.StatusOK, "Daftar kabupaten/kota berhasil dimuat", cities)
}
