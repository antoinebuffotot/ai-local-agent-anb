#!/bin/bash
# Default configuration for the AI training lab.
# Values changed from the menu are saved in .lab-config (loaded after this file).

SIZE_LINUX='Standard_NC4as_T4_v3' # 4 vCPU - 28 GB RAM - 1x NVIDIA T4 (16 GB VRAM)

# 5 VMs per region (quota by region) - 20 environments max
# NCasT4_v3 availability varies: check `az vm list-skus --size Standard_NC4as_T4_v3 -l <region>` and change the regions if needed
LOCATION1='francecentral'
LOCATION2='westeurope'
LOCATION3='northeurope'
LOCATION4='uksouth'

# AI models pulled by Ollama on each VM
LLM_MODEL='gpt-oss:20b'
EMBED_MODEL='nomic-embed-text'
OLLAMA_CONTEXT_LENGTH='32768'    # default context window of Ollama (Claude Code needs a large one; lower it if the T4 VRAM is short)

# Menu defaults
DOMAIN_NAME_DEFAULT='aitraining'
PASSWORD='DummyP@ssword00'
START_ENV=0
NBENV=3
OPENLLMETRY_ENABLED='N'          # Y = traces sent to Dynatrace (OpenLLMetry or OpenInference, see TELEMETRY_TYPE)
TELEMETRY_TYPE='openllmetry'     # openllmetry (default) | openinference (via an OpenTelemetry Collector)
VM_STARTED='N'                   # N = VM deallocated after installation

# Dynatrace (only used if OpenLLMetry is enabled)
MyTenant=''                      # <id>.live.dynatrace.com (also used to check the VM can reach the SaaS tenant)
MyToken=''                       # dt0c01.xxx.yyy

# LLM judge for dt-evals (trainer's shared key, available in the VS Code web of every VM)
JUDGE_PROVIDER='openai'          # openai | anthropic | gemini
JUDGE_MODEL=''                   # empty = default model of the provider
JUDGE_API_KEY=''
