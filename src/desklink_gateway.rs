// DESKLINK-BRAND: backup servers. When the app talks to a backup server that forwards
// to the main server, relay addresses handed out by the main server are reached through
// that backup server too. The app stores the backup host in the "desklink-gateway" option.
use hbb_common::config::Config;

const PRIMARY_HOST: &str = "panel.desklink.ir";
const PRIMARY_IP: &str = "176.97.218.4";
const GATEWAY_HOST: &str = "sg.desklink.ir";

pub fn route(addr: String) -> String {
    let opt = Config::get_option("desklink-gateway");
    let via = match opt.as_str() {
        "" | "N" => return addr,
        "Y" => GATEWAY_HOST.to_owned(),
        host => host.to_owned(),
    };
    if via.is_empty() {
        return addr;
    }
    let routed = match addr.rsplit_once(':') {
        Some((host, port))
            if host.eq_ignore_ascii_case(PRIMARY_HOST)
                || (!PRIMARY_IP.is_empty() && host == PRIMARY_IP) =>
        {
            Some(format!("{via}:{port}"))
        }
        _ => None,
    };
    routed.unwrap_or(addr)
}
