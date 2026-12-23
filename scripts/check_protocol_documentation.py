#!/usr/bin/env python3
"""Check declared current contracts against their source, excluding historical reports.

This guards explicit version, transport and default-value tables. It does not
interpret arbitrary prose or replace executable route and deployment tests.
"""

import pathlib
import re
import sys


def one(pattern: str, source: str, label: str) -> str:
    matches = re.findall(pattern, source)
    if len(matches) != 1:
        raise ValueError(f"{label}: expected one declaration, found {len(matches)}")
    return matches[0]


def check(root: pathlib.Path) -> None:
    version = (root / "Protocol/im_realtime/protocol_version.txt").read_text().strip()
    if not re.fullmatch(r"[0-9]+", version):
        raise ValueError("protocol_version.txt must contain one integer")
    status = (root / "infra/docs/implementation-status.md").read_text()
    # Both the wire policy and the capability table are required claims.
    claims = re.findall(r"\bprotocol\s*(\d+)\b", status)
    if len(claims) < 2 or any(value != version for value in claims):
        raise ValueError(f"implementation-status.md protocol claims {claims!r} must match {version}")

    schema = (root / "infra/sql/schema.sql").read_text()
    schema_ids = set(re.findall(r"im-current-(\d+)", schema))
    readiness = (root / "IMServer/Sources/IMServerInfrastructure/SchemaReadiness.swift").read_text()
    schema_id = one(r'currentSchemaID\s*=\s*"im-current-(\d+)"', readiness, "schema readiness")
    if schema_ids != {schema_id}:
        raise ValueError(f"schema.sql IDs {sorted(schema_ids)!r} must match readiness {schema_id}")
    shell_contract = (root / "infra/scripts/current_schema_contract.sql").read_text()
    shell_schema_ids = set(re.findall(r"im-current-(\d+)", shell_contract))
    if shell_schema_ids != {schema_id}:
        raise ValueError(f"shell schema contract IDs {sorted(shell_schema_ids)!r} must match readiness {schema_id}")
    contract_source = root / "infra/sql/schema_contract.sql"
    generated_swift = root / "IMServer/Sources/IMServerInfrastructure/SchemaContractChecks.generated.swift"
    if contract_source.exists() and generated_swift.exists():
        import sync_schema_contract

        parsed_id, relations, fn_hashes = sync_schema_contract.parse_schema(schema)
        parsed_checks = sync_schema_contract.parse_contract_checks(contract_source.read_text())
        if generated_swift.read_text() != sync_schema_contract.render_swift(parsed_id, relations, parsed_checks, fn_hashes):
            raise ValueError("SchemaContractChecks.generated.swift is out of sync; run python3 scripts/sync_schema_contract.py")
        if shell_contract != sync_schema_contract.render_shell_contract(parsed_id, relations, parsed_checks, fn_hashes):
            raise ValueError("infra/scripts/current_schema_contract.sql is out of sync; run python3 scripts/sync_schema_contract.py")
    # Historical introductions such as 'schema 19→20' are not current-ID claims.
    schema_claims = re.findall(r"(?:im-current-|\bcurrent)(\d+)\b", status)
    if not schema_claims or any(value != schema_id for value in schema_claims):
        raise ValueError(f"implementation-status.md schema claims {schema_claims!r} must match {schema_id}")


if __name__ == "__main__":
    root = pathlib.Path(__file__).resolve().parents[1]
    try:
        check(root)
    except (OSError, ValueError) as error:
        print(f"current documentation mismatch: {error}", file=sys.stderr)
        sys.exit(1)
    print("current protocol, schema, message transport and configuration defaults match their sources.")
