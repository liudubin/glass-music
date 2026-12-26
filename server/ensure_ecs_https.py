#!/usr/bin/env python3
"""Ensure the ECS instance's security group allows inbound TCP 443.

Usage: ensure_ecs_https.py <region-id> <instance-id>

Uses the same ALIYUN_AK_ID / ALIYUN_AK_SECRET secrets as the DNS script.
If the AccessKey lacks ECS permission the command fails with the API error.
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

VERSION = "2014-05-26"


class ApiError(Exception):
    def __init__(self, action, http_status, code, message):
        super().__init__(
            "Aliyun ECS %s failed (HTTP %s): %s: %s"
            % (action, http_status, code, message)
        )
        self.action = action
        self.http_status = http_status
        self.code = code
        self.message = message


def percent_encode(value):
    return urllib.parse.quote(str(value), safe="-_.~")


def call(region, action, **extra):
    access_key = os.environ.get("ALIYUN_AK_ID", "")
    access_secret = os.environ.get("ALIYUN_AK_SECRET", "")
    if not access_key or not access_secret:
        raise SystemExit("ALIYUN_AK_ID / ALIYUN_AK_SECRET are missing")

    params = {
        "Action": action,
        "Format": "JSON",
        "Version": VERSION,
        "AccessKeyId": access_key,
        "SignatureMethod": "HMAC-SHA1",
        "SignatureVersion": "1.0",
        "Timestamp": datetime.datetime.now(datetime.timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%SZ"
        ),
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

    endpoint = "https://ecs.%s.aliyuncs.com/" % region
    url = endpoint + "?" + urllib.parse.urlencode(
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
            code = payload.get("Code", "Unknown")
            message = payload.get("Message", body)
        except ValueError:
            code = "Unknown"
            message = body[:500]
        raise ApiError(action, error.code, code, message) from None
    except urllib.error.URLError as error:
        raise SystemExit(
            "Aliyun ECS %s failed: %s" % (action, error.reason)
        ) from None


def security_group_ids(region, instance_id):
    response = call(
        region, "DescribeInstanceAttribute", RegionId=region, InstanceId=instance_id
    )
    root = response.get("Instance") or response
    groups = (root.get("SecurityGroupIds") or {}).get("SecurityGroupId") or []
    if isinstance(groups, str):
        groups = [groups]
    return [group for group in groups if group]


def ensure_rule(region, group_id):
    try:
        call(
            region,
            "AuthorizeSecurityGroup",
            RegionId=region,
            SecurityGroupId=group_id,
            IpProtocol="tcp",
            PortRange="443/443",
            SourceCidrIp="0.0.0.0/0",
            Policy="accept",
            Priority=1,
            Description="Glass Music HTTPS 443",
        )
        print("ECS: %s ingress tcp/443 created" % group_id)
    except ApiError as error:
        if "Duplicate" in error.code or "AlreadyExists" in error.code:
            print("ECS: %s ingress tcp/443 already open" % group_id)
            return
        raise


def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: ensure_ecs_https.py <region-id> <instance-id>")
    region, instance_id = sys.argv[1], sys.argv[2]
    print("ECS: region=%s instance=%s" % (region, instance_id))
    try:
        groups = security_group_ids(region, instance_id)
    except ApiError as error:
        if error.code == "Forbidden.RAM":
            print(
                "ECS: AccessKey lacks ECS permission; open inbound tcp/443 "
                "manually in the Aliyun console"
            )
            return
        raise
    if not groups:
        raise SystemExit("ECS: no security group found on instance")
    print("ECS: security groups=%s" % ", ".join(groups))
    for group_id in groups:
        ensure_rule(region, group_id)
    print("ECS: inbound tcp/443 is allowed")


if __name__ == "__main__":
    main()
