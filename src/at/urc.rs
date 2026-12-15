//! Completion of delayed Quectel result sets. Keep USB packet boundaries
//! independent of the modem's line and record boundaries.
use std::net::IpAddr;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum QuectelResult {
    Ping { requests: Option<u32> },
    Ntp,
    Dns,
}

impl QuectelResult {
    pub(crate) fn for_command(command: &str, marker: &str) -> Option<Self> {
        let (name, args) = command.trim().split_once('=')?;
        if args.trim() == "?" {
            return None;
        }
        let marker = marker.trim_start();
        match name.to_ascii_uppercase().as_str() {
            "AT+QPING" if marker.starts_with("+QPING:") => Some(Self::Ping {
                requests: args.split(',').nth(3).and_then(|v| v.trim().parse().ok()),
            }),
            "AT+QNTP" if marker.starts_with("+QNTP:") => Some(Self::Ntp),
            "AT+QIDNSGIP" if dns_fields(marker).is_some() => Some(Self::Dns),
            _ => None,
        }
    }

    // None means the original read must continue under the same deadline.
    pub(crate) fn result(self, text: &str) -> Option<Result<(), String>> {
        // A USB read can end anywhere, including halfway through a final
        // count or the next notification already in this buffer.
        let complete = text.strip_suffix('\n')?;
        let mut accepted = false;
        let mut finished = false;
        let mut expected = None;
        let mut addresses = 0;
        for line in complete.lines().map(str::trim) {
            if line == "OK" {
                accepted = true;
                continue;
            }
            match self {
                Self::Ping { requests } => {
                    let Some(body) = line.strip_prefix("+QPING:") else {
                        continue;
                    };
                    // An individual request can time out (e.g. 569) before
                    // the final summary. Only the summary ends the wait.
                    if !finished && is_ping_indication(body) {
                        continue;
                    }
                    let Some(summary) = ping_summary(body) else {
                        return Some(Err("invalid +QPING final counters".into()));
                    };
                    if finished || requests.is_some_and(|n| n != summary.sent) {
                        return Some(Err("inconsistent +QPING final counters".into()));
                    }
                    finished = true;
                }
                Self::Ntp => {
                    let Some(body) = line.strip_prefix("+QNTP:") else {
                        continue;
                    };
                    let (code, time) = body.trim().split_once(',').unwrap_or((body.trim(), ""));
                    if let Some(error) = result_error("+QNTP", code) {
                        return Some(Err(error));
                    }
                    if finished || !quoted(time.trim()).is_some_and(valid_timestamp) {
                        return Some(Err("invalid +QNTP timestamp".into()));
                    }
                    finished = true;
                }
                Self::Dns => {
                    let Some(body) = dns_fields(line) else {
                        continue;
                    };
                    if body.starts_with('"') {
                        if expected.is_none()
                            || finished
                            || !quoted(body).is_some_and(|s| s.parse::<IpAddr>().is_ok())
                        {
                            return Some(Err("unexpected or invalid dnsgip address".into()));
                        }
                        addresses += 1;
                        finished = expected == Some(addresses);
                    } else {
                        let mut fields = body.split(',').map(str::trim);
                        if let Some(error) = result_error("dnsgip", fields.next().unwrap_or("")) {
                            return Some(Err(error));
                        }
                        let count = fields.next().and_then(|s| s.parse::<usize>().ok());
                        let ttl = fields.next().and_then(|s| s.parse::<u32>().ok());
                        if expected.is_some()
                            || count.is_none_or(|n| n == 0)
                            || ttl.is_none()
                            || fields.next().is_some()
                        {
                            return Some(Err("invalid dnsgip result header".into()));
                        }
                        expected = count;
                    }
                }
            }
        }
        (accepted && finished).then_some(Ok(()))
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct PingSummary {
    pub sent: u32,
    pub received: u32,
    pub lost: u32,
}

fn is_ping_indication(body: &str) -> bool {
    let fields: Vec<_> = body.split(',').map(str::trim).collect();
    match fields.as_slice() {
        [code] => code.parse::<u32>().is_ok_and(|code| code != 0),
        ["0", host, bytes, time, ttl] => {
            !host.is_empty() && [bytes, time, ttl].iter().all(|s| s.parse::<u32>().is_ok())
        }
        _ => false,
    }
}

// Both the read boundary and the reported statistics use the same counters.
pub(crate) fn ping_summary(body: &str) -> Option<PingSummary> {
    let mut fields = body.split(',').map(|s| s.trim().parse::<u32>().ok());
    let [
        Some(0),
        Some(sent),
        Some(received),
        Some(lost),
        Some(_),
        Some(_),
        Some(_),
    ] = std::array::from_fn(|_| fields.next().flatten())
    else {
        return None;
    };
    (fields.next().is_none() && sent > 0 && received.checked_add(lost) == Some(sent)).then_some(
        PingSummary {
            sent,
            received,
            lost,
        },
    )
}

fn dns_fields(line: &str) -> Option<&str> {
    let body = line
        .strip_prefix("+QIURC:")?
        .trim_start()
        .strip_prefix("\"dnsgip\"")?
        .trim_start();
    // A wait marker may stop at the URC name. In a modem response this
    // empty body instead fails the mandatory result-code check.
    if body.is_empty() {
        return Some("");
    }
    Some(body.strip_prefix(',')?.trim_start())
}

fn result_error(name: &str, code: &str) -> Option<String> {
    match code.trim().parse::<u32>() {
        Ok(0) => None,
        Ok(n) => Some(format!("{name} result code {n}")),
        Err(_) => Some(format!("invalid {name} result code")),
    }
}

fn quoted(s: &str) -> Option<&str> {
    s.strip_prefix('"')?.strip_suffix('"')
}

// Quectel TCP/IP application note §2.3.15, YYYY/MM/DD,hh:mm:ss±zz.
fn valid_timestamp(s: &str) -> bool {
    if !s.is_ascii() || s.len() != 22 || !matches!(&s[19..20], "+" | "-") {
        return false;
    }
    let bytes = s.as_bytes();
    if [bytes[4], bytes[7], bytes[10], bytes[13], bytes[16]] != *b"//,::" {
        return false;
    }
    let number = |part: &str| part.bytes().all(|b| b.is_ascii_digit()) && !part.is_empty();
    let parts = [
        &s[..4],
        &s[5..7],
        &s[8..10],
        &s[11..13],
        &s[14..16],
        &s[17..19],
        &s[20..],
    ];
    if !parts.into_iter().all(number) {
        return false;
    }
    let year = s[..4].parse::<u32>().unwrap_or_default();
    let days = match &s[5..7] {
        "02" if year.is_multiple_of(400)
            || (year.is_multiple_of(4) && !year.is_multiple_of(100)) =>
        {
            "29"
        }
        "02" => "28",
        "04" | "06" | "09" | "11" => "30",
        "01" | "03" | "05" | "07" | "08" | "10" | "12" => "31",
        _ => return false,
    };
    ("01"..=days).contains(&&s[8..10])
        && &s[11..13] <= "23"
        && &s[14..16] <= "59"
        && &s[17..19] <= "59"
        && &s[20..] <= if bytes[19] == b'-' { "48" } else { "56" }
}
