#!/usr/bin/env python3
"""Ensure the Glass Music domain's apex and www A records point at the update server.

Uses the Alibaba Cloud DNS (Alidns) RPC API with the repository's existing
ALIYUN_AK_ID / ALIYUN_AK_SECRET secrets. The script only touches A records for
the two hostnames it manages; any other record type on those hostnames is
reported as a conflict instead of being overwritten.
"""

import base64
import datetime
import hashlib
import hmac
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid

DOMAIN = os.environ.get("GLASSMUSIC_DOMAIN", "glassmusic.xin")
TARGET = os.environ.get("GLASSMUSIC_IP", "8.163.69.242")
TTL = int(os.environ.get("GLASSMUSIC_DNS_TTL", "600"))
HOSTNAMES = ("@", "www")
ENDPOINT = "https://alidns.aliyuncs.com/"


def percent_encode(value):
    return urllib.parse.quote(str(value), safe="-_.~")


def call(action, **extra):
    access_key = os.environ.get("ALIYUN_AK_ID", "")
    access_secret = os.environ.get("ALIYUN_AK_SECRET", "")
    if not access_key or not access_secret:
        raise SystemExit("ALIYUN_AK_ID / ALIYUN_AK_SECRET are missing")

    params = {
        "Action": action,
        "Format": "JSON",
        "Version": "2015-01-09",
        "AccessKeyId": access_key,
        "SignatureMethod": "HMAC-SHA1",
        "SignatureVersion": "1.0",
        "Timestamp": datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ"),
        "SignatureNonce": uuid.uuid4().hex,
    }
    params.update(extra)

    canonical = "&".join(
        "%s=%s" % (percent_encode(k), percent_encode(v))
        for k, v in sorted(params.items())
    )
    string_to_sign = "GET&%2F&" + percent_encode(canonical)
    digest = hmac.new(
        (access_secret + "&").encode("utf-8"),
        string_to_sign.encode("utf-8"),
        hashlib.sha1,
    ).digest()
    params["Signature"] = base64.b64encode(digest).decode("ascii")

    url = ENDPOINT + "?" + urllib.parse.urlencode(
        params, quote_via=urllib.parse.quote, safe="-_.~"
    )
    request = urllib.request.Request(
        url, headers={"User-Agent": "glassmusic-ssl-deploy"}
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as error:
        body = error.read().decode("utf-8", "replace")
        try:
            payload = json.loads(body)
            detail = "%s: %s" % (
                payload.get("Code", "Unknown"),
                payload.get("Message", body),
            )
        except ValueError:
            detail = body[:500]
        raise SystemExit(
            "Aliyun DNS %s failed (HTTP %s): %s"
            % (action, error.code, detail)
        ) from None
    except urllib.error.URLError as error:
        raise SystemExit("Aliyun DNS %s failed: %s" % (action, error.reason)) from None


def list_records():
    records = []
    page = 1
    while True:
        data = call(
            "DescribeDomainRecords",
            DomainName=DOMAIN,
            PageSize=100,
            PageNumber=page,
        )
        batch = (data.get("DomainRecords") or {}).get("Record") or []
        records.extend(batch)
        total = int(data.get("TotalCount") or 0)
        if not batch or len(records) >= total:
            return records
        page += 1


def main():
    records = list_records()
    print(
        "DNS: %s currently has %d record(s), target %s, TTL %d"
        % (DOMAIN, len(records), TARGET, TTL)
    )

    for rr in HOSTNAMES:
        matches = [
            record
            for record in records
            if record.get("RR") == rr
            or (rr == "@" and record.get("RR") in ("", "@"))
        ]
        a_records = [record for record in matches if record.get("Type") == "A"]
        if a_records:
            record = a_records[0]
            if record.get("Value") == TARGET:
                print("DNS: %s A %s unchanged" % (rr, TARGET))
                continue
            call(
                "UpdateDomainRecord",
                RecordId=record["RecordId"],
                RR=rr,
                Type="A",
                Value=TARGET,
                TTL=TTL,
            )
            print(
                "DNS: %s A %s -> %s updated"
                % (rr, record.get("Value"), TARGET)
            )
            continue

        conflicts = [
            record
            for record in matches
            if record.get("Type") not in ("NS", "SOA")
        ]
        if conflicts:
            details = ", ".join(
                "%s=%s" % (record.get("Type"), record.get("Value"))
                for record in conflicts
            )
            raise SystemExit(
                "DNS: %s has a conflicting non-A record (%s); refusing to overwrite"
                % (rr, details)
            )

        call(
            "AddDomainRecord",
            DomainName=DOMAIN,
            RR=rr,
            Type="A",
            Value=TARGET,
            TTL=TTL,
        )
        print("DNS: %s A %s created" % (rr, TARGET))

    print("DNS: A records are in place for %s and www.%s" % (DOMAIN, DOMAIN))


if __name__ == "__main__":
    main()
