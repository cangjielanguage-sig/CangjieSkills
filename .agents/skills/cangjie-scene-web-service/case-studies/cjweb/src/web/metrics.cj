package cjweb.web

import cjweb.errors.*
import std.collection.*
import std.sync.AtomicInt64

/**
 * 指标集合在构造期一次性建好，之后只做原子读写，不再插入键：
 * 这样 HashMap 本身是只读的，无需并发容器也不会有竞态。
 */
public class Metrics {
    private let counters = HashMap<String, AtomicInt64>()
    private let inFlight = AtomicInt64(0)

    public init() {
        for (name in ["requests_total", "responses_2xx", "responses_4xx", "responses_5xx",
            "request_duration_ms_sum", "panics_total"]) {
            counters.add(name, AtomicInt64(0))
        }
    }

    private func counter(name: String): AtomicInt64 {
        match (counters.get(name)) {
            case Some(c) => c
            case None => throw AppException(Internal, "服务器内部错误", "未注册的指标 ${name}")
        }
    }

    public func incBy(name: String, delta: Int64): Unit {
        counter(name).fetchAdd(delta)
    }

    public func enter(): Unit {
        inFlight.fetchAdd(1)
    }

    public func leave(): Unit {
        inFlight.fetchSub(1)
    }

    public func record(status: UInt16, durationMs: Int64): Unit {
        incBy("requests_total", 1)
        incBy("request_duration_ms_sum", durationMs)
        if (status >= 500) {
            incBy("responses_5xx", 1)
        } else if (status >= 400) {
            incBy("responses_4xx", 1)
        } else if (status >= 200 && status < 300) {
            incBy("responses_2xx", 1)
        }
    }

    public func value(name: String): Int64 {
        return counter(name).load()
    }

    /** Prometheus 文本格式，可直接被抓取端消费。 */
    public func render(): String {
        let sb = StringBuilder()
        sb.append("# TYPE cjweb_requests_total counter\n")
        sb.append("cjweb_requests_total ${value("requests_total")}\n")
        sb.append("# TYPE cjweb_responses_total counter\n")
        sb.append("cjweb_responses_total{class=\"2xx\"} ${value("responses_2xx")}\n")
        sb.append("cjweb_responses_total{class=\"4xx\"} ${value("responses_4xx")}\n")
        sb.append("cjweb_responses_total{class=\"5xx\"} ${value("responses_5xx")}\n")
        sb.append("# TYPE cjweb_request_duration_ms_sum counter\n")
        sb.append("cjweb_request_duration_ms_sum ${value("request_duration_ms_sum")}\n")
        sb.append("# TYPE cjweb_panics_total counter\n")
        sb.append("cjweb_panics_total ${value("panics_total")}\n")
        sb.append("# TYPE cjweb_in_flight_requests gauge\n")
        sb.append("cjweb_in_flight_requests ${inFlight.load()}\n")
        return sb.toString()
    }
}
