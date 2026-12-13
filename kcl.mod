[package]
name = "airlock_microgateway"
edition = "v0.13.1"
version = "0.1.1"
description = "KPlan handler: login at the gateway with Airlock Microgateway"

[dependencies]
engine = { oci = "oci://ghcr.io/kplan-k8s/engine", tag = "0.1.25" }
schema = { oci = "oci://ghcr.io/kplan-k8s/schema", tag = "0.1.18" }
