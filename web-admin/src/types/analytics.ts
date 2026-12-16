// ============================================================================
// DOMAIN TYPES: ANALITIK EKSEKUTIF, HEATMAP, ASAL WISATAWAN & BENCHMARK SLA
// ============================================================================

export interface ApiTelemetryLog {
  id: string;
  endpoint_path: string;
  http_method: string;
  status_code: number;
  latency_ms: number;
  cache_hit: boolean;
  recorded_at: string;
}

export interface RegencyHeatmapData {
  id: string;
  name: string;
  code: string;
  crowd_status: 'Sepi' | 'Sedang' | 'Ramai' | 'Overload';
  visitor_count_week: number;
  domestic_pct: number;
  foreign_myr_pct: number;
  top_destination: string;
  wa_leads_count: number;
  personal_visitors_est?: number;
  group_visitors_est?: number;
}

// Distribusi Asal Wisatawan Dispar (GET /api/v1/analytics/dispar/visitor-origins)
export interface VisitorOriginProvinceItem {
  id: string;
  name: string;
  total_users: number;
}

export interface VisitorOriginCityItem {
  id: string;
  name: string;
  province_id: string;
  province_name: string;
  total_users: number;
}

export interface DisparVisitorOriginsData {
  total_registered_users: number;
  total_with_origin: number;
  unspecified_count: number;
  sumbar_count: number;
  outside_sumbar_count: number;
  by_province: VisitorOriginProvinceItem[];
  by_city: VisitorOriginCityItem[];
}

export interface BenchmarkRunResult {
  run_id: string;
  timestamp: string;
  concurrency: number;
  total_requests: number;
  latency_ms: number;
  latency_p50_ms: number;
  latency_p95_ms: number;
  latency_p99_ms: number;
  throughput_qps: number;
  error_rate_pct: number;
  memory_usage_mb: number;
  status: 'OPTIMAL' | 'NORMAL' | 'WARNING';
}

export interface SystemBenchmarkMetrics {
  server_uptime_pct: number;
  api_response_time_ms: number;
  go_engine_latency_ms: number;
  postgres_spatial_query_ms: number;
  panorama_load_speed_sec: number;
  database_connection_pool: string;
  cache_hit_rate_pct: number;
  backend_version: string;
  memory_allocated_mb: number;
  requests_per_second: number;
  last_stress_test_date: string;
  system_status: 'OPERATIONAL' | 'DEGRADED' | 'MAINTENANCE';
  benchmark_history: BenchmarkRunResult[];
}
