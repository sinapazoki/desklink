// DESKLINK-BRAND: second way in. When the app has switched to the gateway server (a
// machine abroad that forwards every DeskLink port to the main server), relay addresses
// that the main server hands out are reached through the gateway as well.
use hbb_common::config::Config;

const PRIMARY_HOST: &str = "__DESKLINK_HOST__";
const PRIMARY_IP: &str = "__DESKLINK_IP__";
const GATEWAY_HOST: &str = "__DESKLINK_GATEWAY__";

pub fn route(addr: String) -> String {
    if GATEWAY_HOST.is_empty() || Config::get_option("desklink-gateway") != "Y" {
        return addr;
    }
    let routed = match addr.rsplit_once(':') {
        Some((host, port))
            if host.eq_ignore_ascii_case(PRIMARY_HOST)
                || (!PRIMARY_IP.is_empty() && host == PRIMARY_IP) =>
        {
            Some(format!("{GATEWAY_HOST}:{port}"))
        }
        _ => None,
    };
    routed.unwrap_or(addr)
}
