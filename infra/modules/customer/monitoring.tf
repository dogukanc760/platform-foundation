
locals {
  ns = var.customer_name

  dashboard = {
    title         = "Platform — ${var.customer_name}"
    uid           = "platform-${var.customer_name}"
    schemaVersion = 38
    refresh       = "30s"
    tags          = ["platform", var.customer_name]
    time          = { from = "now-3h", to = "now" }
    timezone      = "browser"

    templating = {
      list = [
        {
          name    = "namespace"
          type    = "constant"
          current = { value = var.customer_name }
          hide    = 2
        },
        {
          name       = "pod"
          type       = "query"
          datasource = { type = "prometheus", uid = "prometheus" }
          definition = "label_values(kube_pod_info{namespace=\"${var.customer_name}\"}, pod)"
          refresh    = 2
          includeAll = true
          allValue   = ".*"
          label      = "Pod"
        }
      ]
    }

    panels = [

      { id = 1, type = "row", title = "🟢 Genel Durum", gridPos = { h = 1, w = 24, x = 0, y = 0 } },

      { id          = 2, title = "Running Pod", type = "stat", gridPos = { h = 4, w = 4, x = 0, y = 1 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "none" },
        fieldConfig = { defaults = { thresholds = { mode = "absolute", steps = [{ color = "red", value = null }, { color = "yellow", value = 1 }, { color = "green", value = 3 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "count(kube_pod_status_phase{namespace=\"${var.customer_name}\",phase=\"Running\"}) or vector(0)", legendFormat = "Running", refId = "A" }]
      },

      { id          = 3, title = "Pending Pod", type = "stat", gridPos = { h = 4, w = 4, x = 4, y = 1 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "none" },
        fieldConfig = { defaults = { thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 1 }, { color = "red", value = 3 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "count(kube_pod_status_phase{namespace=\"${var.customer_name}\",phase=\"Pending\"}) or vector(0)", legendFormat = "Pending", refId = "A" }]
      },

      { id          = 4, title = "CrashLoop / Failed Pod", type = "stat", gridPos = { h = 4, w = 4, x = 8, y = 1 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "none" },
        fieldConfig = { defaults = { thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "orange", value = 1 }, { color = "red", value = 3 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "count(kube_pod_container_status_waiting_reason{namespace=\"${var.customer_name}\",reason=~\"CrashLoopBackOff|OOMKilled|Error\"}) or vector(0)", legendFormat = "Crash", refId = "A" }]
      },

      { id          = 5, title = "Toplam Restart (1s)", type = "stat", gridPos = { h = 4, w = 4, x = 12, y = 1 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "area" },
        fieldConfig = { defaults = { thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 5 }, { color = "red", value = 20 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "sum(increase(kube_pod_container_status_restarts_total{namespace=\"${var.customer_name}\"}[1h])) or vector(0)", legendFormat = "Restart", refId = "A" }]
      },

      { id          = 6, title = "API Availability (1s)", type = "stat", gridPos = { h = 4, w = 4, x = 16, y = 1 },
        options     = { reduceOptions = { calcs = ["mean"] }, colorMode = "background", graphMode = "none" },
        fieldConfig = { defaults = { unit = "percentunit", thresholds = { mode = "absolute", steps = [{ color = "red", value = null }, { color = "yellow", value = 0.95 }, { color = "green", value = 0.99 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "avg_over_time(up{namespace=\"${var.customer_name}\"}[1h]) or vector(1)", legendFormat = "Uptime", refId = "A" }]
      },

      { id          = 7, title = "Redis Bağlı İstemci", type = "stat", gridPos = { h = 4, w = 4, x = 20, y = 1 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "none" },
        fieldConfig = { defaults = { thresholds = { mode = "absolute", steps = [{ color = "yellow", value = null }, { color = "green", value = 1 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "redis_connected_clients{namespace=\"${var.customer_name}\"} or vector(0)", legendFormat = "Clients", refId = "A" }]
      },

      { id = 10, type = "row", title = "⚙️ CPU & Memory", gridPos = { h = 1, w = 24, x = 0, y = 5 } },

      { id          = 11, title = "CPU Kullanımı — Pod Bazlı", type = "timeseries", gridPos = { h = 8, w = 12, x = 0, y = 6 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "table", placement = "bottom", calcs = ["mean", "max", "last"] } },
        fieldConfig = { defaults = { unit = "cores", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 10 } } },
        targets     = [{ expr = "sum(rate(container_cpu_usage_seconds_total{namespace=\"${var.customer_name}\",container!=\"\",container!=\"POD\"}[2m])) by (pod)", legendFormat = "{{ pod }}", refId = "A" }]
      },

      { id          = 12, title = "Memory Kullanımı — Pod Bazlı", type = "timeseries", gridPos = { h = 8, w = 12, x = 12, y = 6 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "table", placement = "bottom", calcs = ["mean", "max", "last"] } },
        fieldConfig = { defaults = { unit = "bytes", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 10 } } },
        targets     = [{ expr = "sum(container_memory_working_set_bytes{namespace=\"${var.customer_name}\",container!=\"\",container!=\"POD\"}) by (pod)", legendFormat = "{{ pod }}", refId = "A" }]
      },

      { id          = 13, title = "CPU Request Kullanım %", type = "gauge", gridPos = { h = 6, w = 6, x = 0, y = 14 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, showThresholdMarkers = true },
        fieldConfig = { defaults = { unit = "percent", min = 0, max = 100, thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 70 }, { color = "red", value = 90 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "sum(rate(container_cpu_usage_seconds_total{namespace=\"${var.customer_name}\",container!=\"\"}[2m])) / sum(kube_pod_container_resource_requests{namespace=\"${var.customer_name}\",resource=\"cpu\"}) * 100", legendFormat = "CPU %", refId = "A" }]
      },

      { id          = 14, title = "Memory Limit Kullanım %", type = "gauge", gridPos = { h = 6, w = 6, x = 6, y = 14 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, showThresholdMarkers = true },
        fieldConfig = { defaults = { unit = "percent", min = 0, max = 100, thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 70 }, { color = "red", value = 90 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "sum(container_memory_working_set_bytes{namespace=\"${var.customer_name}\",container!=\"\"}) / sum(kube_pod_container_resource_limits{namespace=\"${var.customer_name}\",resource=\"memory\"}) * 100", legendFormat = "Memory %", refId = "A" }]
      },

      { id          = 15, title = "Container CPU Sıralaması", type = "bargauge", gridPos = { h = 6, w = 12, x = 12, y = 14 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, orientation = "horizontal", displayMode = "gradient", showUnfilled = true },
        fieldConfig = { defaults = { unit = "cores", color = { mode = "continuous-GrYlRd" } } },
        targets     = [{ expr = "sort_desc(sum(rate(container_cpu_usage_seconds_total{namespace=\"${var.customer_name}\",container!=\"\",container!=\"POD\"}[2m])) by (container))", legendFormat = "{{ container }}", refId = "A" }]
      },

      { id = 20, type = "row", title = "🌐 Network & HTTP", gridPos = { h = 1, w = 24, x = 0, y = 20 } },

      { id          = 21, title = "Network I/O (RX / TX)", type = "timeseries", gridPos = { h = 8, w = 12, x = 0, y = 21 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "table", placement = "bottom", calcs = ["mean", "last"] } },
        fieldConfig = { defaults = { unit = "Bps", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 8 } } },
        targets = [
          { expr = "sum(rate(container_network_receive_bytes_total{namespace=\"${var.customer_name}\"}[2m])) by (pod)", legendFormat = "RX {{ pod }}", refId = "A" },
          { expr = "sum(rate(container_network_transmit_bytes_total{namespace=\"${var.customer_name}\"}[2m])) by (pod)", legendFormat = "TX {{ pod }}", refId = "B" }
        ]
      },

      { id          = 22, title = "HTTP Request Rate (status code)", type = "timeseries", gridPos = { h = 8, w = 12, x = 12, y = 21 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "table", placement = "bottom", calcs = ["mean", "max", "last"] } },
        fieldConfig = { defaults = { unit = "reqps", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 8 } } },
        targets     = [{ expr = "sum(rate(http_requests_total{namespace=\"${var.customer_name}\"}[2m])) by (status_code)", legendFormat = "HTTP {{ status_code }}", refId = "A" }]
      },

      { id          = 23, title = "5xx Hata Oranı", type = "stat", gridPos = { h = 4, w = 6, x = 0, y = 29 },
        options     = { reduceOptions = { calcs = ["mean"] }, colorMode = "background", graphMode = "area" },
        fieldConfig = { defaults = { unit = "percentunit", thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 0.01 }, { color = "red", value = 0.05 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "sum(rate(http_requests_total{namespace=\"${var.customer_name}\",status_code=~\"5..\"}[5m])) / sum(rate(http_requests_total{namespace=\"${var.customer_name}\"}[5m]))", legendFormat = "5xx", refId = "A" }]
      },

      { id          = 24, title = "Ort. Yanıt Süresi (p50)", type = "stat", gridPos = { h = 4, w = 6, x = 6, y = 29 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "area" },
        fieldConfig = { defaults = { unit = "ms", thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 500 }, { color = "red", value = 2000 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "histogram_quantile(0.50, sum(rate(http_request_duration_ms_bucket{namespace=\"${var.customer_name}\"}[5m])) by (le)) * 1000", legendFormat = "p50", refId = "A" }]
      },

      { id          = 25, title = "Yanıt Süresi p99", type = "stat", gridPos = { h = 4, w = 6, x = 12, y = 29 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "area" },
        fieldConfig = { defaults = { unit = "ms", thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 1000 }, { color = "red", value = 5000 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "histogram_quantile(0.99, sum(rate(http_request_duration_ms_bucket{namespace=\"${var.customer_name}\"}[5m])) by (le)) * 1000", legendFormat = "p99", refId = "A" }]
      },

      { id          = 26, title = "Aktif WebSocket Bağlantıları", type = "stat", gridPos = { h = 4, w = 6, x = 18, y = 29 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "none" },
        fieldConfig = { defaults = { thresholds = { mode = "absolute", steps = [{ color = "blue", value = null }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "sum(websocket_connections_active{namespace=\"${var.customer_name}\"}) or vector(0)", legendFormat = "WS", refId = "A" }]
      },

      { id = 30, type = "row", title = "🔴 Redis", gridPos = { h = 1, w = 24, x = 0, y = 33 } },

      { id          = 31, title = "Redis Memory (Used / Max)", type = "timeseries", gridPos = { h = 7, w = 12, x = 0, y = 34 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "list", placement = "bottom" } },
        fieldConfig = { defaults = { unit = "bytes", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 15 } } },
        targets = [
          { expr = "redis_memory_used_bytes{namespace=\"${var.customer_name}\"}", legendFormat = "Used", refId = "A" },
          { expr = "redis_memory_max_bytes{namespace=\"${var.customer_name}\"}", legendFormat = "Max", refId = "B" }
        ]
      },

      { id          = 32, title = "Redis Komut/s (Hit & Miss)", type = "timeseries", gridPos = { h = 7, w = 12, x = 12, y = 34 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "list", placement = "bottom" } },
        fieldConfig = { defaults = { unit = "ops", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 8 } } },
        targets = [
          { expr = "rate(redis_keyspace_hits_total{namespace=\"${var.customer_name}\"}[2m])", legendFormat = "Hit/s", refId = "A" },
          { expr = "rate(redis_keyspace_misses_total{namespace=\"${var.customer_name}\"}[2m])", legendFormat = "Miss/s", refId = "B" },
          { expr = "rate(redis_commands_processed_total{namespace=\"${var.customer_name}\"}[2m])", legendFormat = "Total Cmd/s", refId = "C" }
        ]
      },

      { id          = 33, title = "Redis DB Key Sayısı", type = "bargauge", gridPos = { h = 5, w = 8, x = 0, y = 41 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, orientation = "horizontal", displayMode = "basic" },
        fieldConfig = { defaults = { color = { mode = "continuous-BlPu" } } },
        targets     = [{ expr = "redis_db_keys{namespace=\"${var.customer_name}\"}", legendFormat = "{{ db }}", refId = "A" }]
      },

      { id          = 34, title = "Redis Uptime", type = "stat", gridPos = { h = 5, w = 4, x = 8, y = 41 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, colorMode = "background", graphMode = "none" },
        fieldConfig = { defaults = { unit = "s", color = { mode = "fixed", fixedColor = "green" } } },
        targets     = [{ expr = "redis_uptime_in_seconds{namespace=\"${var.customer_name}\"}", legendFormat = "Uptime", refId = "A" }]
      },

      { id          = 35, title = "Redis Expired Keys/s", type = "stat", gridPos = { h = 5, w = 4, x = 12, y = 41 },
        options     = { reduceOptions = { calcs = ["mean"] }, colorMode = "background", graphMode = "area" },
        fieldConfig = { defaults = { unit = "ops", thresholds = { mode = "absolute", steps = [{ color = "blue", value = null }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "rate(redis_expired_keys_total{namespace=\"${var.customer_name}\"}[2m])", legendFormat = "Expired/s", refId = "A" }]
      },

      { id          = 36, title = "Redis Evicted Keys/s", type = "stat", gridPos = { h = 5, w = 4, x = 16, y = 41 },
        options     = { reduceOptions = { calcs = ["mean"] }, colorMode = "background", graphMode = "area" },
        fieldConfig = { defaults = { unit = "ops", thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 10 }, { color = "red", value = 100 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "rate(redis_evicted_keys_total{namespace=\"${var.customer_name}\"}[2m])", legendFormat = "Evicted/s", refId = "A" }]
      },

      { id = 40, type = "row", title = "📦 Pod Detayları", gridPos = { h = 1, w = 24, x = 0, y = 46 } },

      { id      = 41, title = "Pod Listesi", type = "table", gridPos = { h = 8, w = 24, x = 0, y = 47 },
        options = { sortBy = [{ displayName = "Restart", desc = true }] },
        fieldConfig = {
          defaults = { color = { mode = "thresholds" } },
          overrides = [{
            matcher = { id = "byName", options = "Restart" }
            properties = [
              { id = "thresholds", value = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 5 }, { color = "red", value = 20 }] } },
              { id = "custom.displayMode", value = "color-background" }
            ]
          }]
        },
        targets = [
          { expr = "kube_pod_status_phase{namespace=\"${var.customer_name}\"} == 1", legendFormat = "", refId = "A", instant = true, format = "table" },
          { expr = "sum(kube_pod_container_status_restarts_total{namespace=\"${var.customer_name}\"}) by (pod)", legendFormat = "", refId = "B", instant = true, format = "table" }
        ],
        transformations = [
          { id = "merge", options = {} },
          { id = "organize", options = { renameByName = { pod = "Pod", phase = "Phase", Value = "Restart" } } }
        ]
      },

      { id          = 42, title = "Pod Restart Geçmişi", type = "timeseries", gridPos = { h = 7, w = 12, x = 0, y = 55 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "table", placement = "bottom", calcs = ["sum"] } },
        fieldConfig = { defaults = { unit = "short", color = { mode = "palette-classic" }, custom = { lineWidth = 2, drawStyle = "bars", fillOpacity = 60 } } },
        targets     = [{ expr = "increase(kube_pod_container_status_restarts_total{namespace=\"${var.customer_name}\"}[5m])", legendFormat = "{{ pod }}/{{ container }}", refId = "A" }]
      },

      { id          = 43, title = "OOM Kill Olayları", type = "timeseries", gridPos = { h = 7, w = 12, x = 12, y = 55 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "list", placement = "bottom" } },
        fieldConfig = { defaults = { unit = "short", color = { mode = "fixed", fixedColor = "red" }, custom = { lineWidth = 2, drawStyle = "bars", fillOpacity = 70 } } },
        targets     = [{ expr = "increase(kube_pod_container_status_last_terminated_reason{namespace=\"${var.customer_name}\",reason=\"OOMKilled\"}[5m])", legendFormat = "{{ pod }}/{{ container }}", refId = "A" }]
      },

      { id = 50, type = "row", title = "💾 Disk & PVC", gridPos = { h = 1, w = 24, x = 0, y = 62 } },

      { id          = 51, title = "Disk I/O (Read / Write)", type = "timeseries", gridPos = { h = 7, w = 12, x = 0, y = 63 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "list", placement = "bottom" } },
        fieldConfig = { defaults = { unit = "Bps", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 8 } } },
        targets = [
          { expr = "sum(rate(container_fs_reads_bytes_total{namespace=\"${var.customer_name}\",container!=\"\"}[2m])) by (pod)", legendFormat = "Read {{ pod }}", refId = "A" },
          { expr = "sum(rate(container_fs_writes_bytes_total{namespace=\"${var.customer_name}\",container!=\"\"}[2m])) by (pod)", legendFormat = "Write {{ pod }}", refId = "B" }
        ]
      },

      { id          = 52, title = "PVC Kullanım %", type = "bargauge", gridPos = { h = 7, w = 12, x = 12, y = 63 },
        options     = { reduceOptions = { calcs = ["lastNotNull"] }, orientation = "horizontal", displayMode = "gradient", showUnfilled = true },
        fieldConfig = { defaults = { unit = "percent", min = 0, max = 100, thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 70 }, { color = "red", value = 90 }] }, color = { mode = "thresholds" } } },
        targets     = [{ expr = "kubelet_volume_stats_used_bytes{namespace=\"${var.customer_name}\"} / kubelet_volume_stats_capacity_bytes{namespace=\"${var.customer_name}\"} * 100", legendFormat = "{{ persistentvolumeclaim }}", refId = "A" }]
      },

      { id = 60, type = "row", title = "📋 Loglar (Loki)", gridPos = { h = 1, w = 24, x = 0, y = 70 } },

      { id      = 61, title = "API Error Logları", type = "logs", gridPos = { h = 8, w = 12, x = 0, y = 71 },
        options = { showTime = true, showLabels = false, wrapLogMessage = true, sortOrder = "Descending", enableLogDetails = true },
        targets = [{ datasource = { type = "loki", uid = "loki" }, expr = "{namespace=\"${var.customer_name}\", container=\"sample-api\"} |= \"error\" | json", refId = "A" }]
      },

      { id      = 62, title = "Warn / Error Logları (Tüm)", type = "logs", gridPos = { h = 8, w = 12, x = 12, y = 71 },
        options = { showTime = true, showLabels = true, wrapLogMessage = true, sortOrder = "Descending", enableLogDetails = true },
        targets = [{ datasource = { type = "loki", uid = "loki" }, expr = "{namespace=\"${var.customer_name}\"} |~ \"(?i)(error|warn|fatal|exception)\"", refId = "A" }]
      },

      { id = 70, type = "row", title = "📡 eBPF RED Metrikleri + Korelasyon", gridPos = { h = 1, w = 24, x = 0, y = 79 } },

      { id          = 71, title = "Beyla — Request Rate", type = "timeseries", gridPos = { h = 8, w = 8, x = 0, y = 80 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "table", placement = "bottom", calcs = ["mean", "max", "last"] } },
        fieldConfig = { defaults = { unit = "reqps", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 10 } } },
        targets     = [{ expr = "sum(rate(http_server_request_duration_seconds_count{k8s_namespace_name=\"${var.customer_name}\"}[2m])) by (http_route)", legendFormat = "{{ http_route }}", refId = "A" }]
      },

      { id          = 72, title = "Beyla — Error Rate (5xx)", type = "timeseries", gridPos = { h = 8, w = 8, x = 8, y = 80 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "table", placement = "bottom", calcs = ["mean", "max"] } },
        fieldConfig = { defaults = { unit = "percentunit", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 15 }, thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "red", value = 0.05 }] } } },
        targets = [{
          expr         = "sum(rate(http_server_request_duration_seconds_count{k8s_namespace_name=\"${var.customer_name}\",http_response_status_code=~\"5..\"}[2m])) / sum(rate(http_server_request_duration_seconds_count{k8s_namespace_name=\"${var.customer_name}\"}[2m]))"
          legendFormat = "5xx oranı"
          refId        = "A"
        }]
      },

      { id          = 73, title = "Beyla — P99 Latency", type = "timeseries", gridPos = { h = 8, w = 8, x = 16, y = 80 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "table", placement = "bottom", calcs = ["mean", "max", "last"] } },
        fieldConfig = { defaults = { unit = "s", color = { mode = "palette-classic" }, custom = { lineWidth = 2, fillOpacity = 10 }, thresholds = { mode = "absolute", steps = [{ color = "green", value = null }, { color = "yellow", value = 2 }, { color = "red", value = 5 }] } } },
        targets     = [{ expr = "histogram_quantile(0.99, sum(rate(http_server_request_duration_seconds_bucket{k8s_namespace_name=\"${var.customer_name}\"}[5m])) by (le, http_route))", legendFormat = "p99 {{ http_route }}", refId = "A" }]
      },

      { id      = 74, title = "Spike Anı Logları (trace_id korelasyonlu)", type = "logs", gridPos = { h = 8, w = 24, x = 0, y = 88 },
        options = { showTime = true, showLabels = true, wrapLogMessage = true, sortOrder = "Descending", enableLogDetails = true },
        targets = [{ datasource = { type = "loki", uid = "loki" }, expr = "{namespace=\"${var.customer_name}\", container=\"sample-api\"} | json | level=~\"error|warn|fatal\" | line_format \"{{.trace_id}} [{{.level}}] {{.msg}}\"", refId = "A" }]
      },

      { id = 80, type = "row", title = "🛡️ Network Policy (Calico Deny Audit)", gridPos = { h = 1, w = 24, x = 0, y = 96 } },

      { id      = 81, title = "Calico Deny Olayları", type = "logs", gridPos = { h = 8, w = 16, x = 0, y = 97 },
        options = { showTime = true, showLabels = true, wrapLogMessage = true, sortOrder = "Descending", enableLogDetails = true },
        targets = [{
          datasource = { type = "loki", uid = "loki" }
          expr       = "{job=\"calico-deny\"} |~ \"calico-packet\""
          refId      = "A"
        }]
      },

      { id          = 82, title = "Deny Paket Sayısı / dk", type = "timeseries", gridPos = { h = 8, w = 8, x = 16, y = 97 },
        options     = { tooltip = { mode = "multi" }, legend = { displayMode = "list", placement = "bottom" } },
        fieldConfig = { defaults = { unit = "short", color = { mode = "fixed", fixedColor = "red" }, custom = { lineWidth = 2, drawStyle = "bars", fillOpacity = 60 } } },
        targets = [{
          datasource   = { type = "loki", uid = "loki" }
          expr         = "sum(count_over_time({job=\"calico-deny\"} |~ \"calico-packet\" [1m]))"
          legendFormat = "Deny/dk"
          refId        = "A"
        }]
      }
    ]
  }
}

resource "kubernetes_config_map_v1" "grafana_dashboard_platform" {
  metadata {
    name      = "grafana-dashboard-platform-${var.customer_name}"
    namespace = kubernetes_namespace.this.metadata[0].name
    labels = {
      grafana_dashboard = "1"
    }
    annotations = {
      grafana_folder = "Platform / ${var.customer_name}"
    }
  }

  data = {
    "platform-overview.json" = jsonencode(local.dashboard)
  }
}
