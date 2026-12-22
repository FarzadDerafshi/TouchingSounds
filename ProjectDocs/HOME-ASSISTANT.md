# Home Assistant: play when you arrive, switch off when you leave

Home Assistant reports where you are; TouchingSounds (`app/arrival.py`) decides what to do.
Home Assistant holds no rules, and TouchingSounds needs no Home Assistant login.

## What you need
- Your phone in the Home Assistant app, with location set to *Always*, linked to your person.
- A zone called **Office** (*Home* exists already), if a speaker is there.

## 1. `configuration.yaml`

Add this, with your TouchingSounds server's LAN address, then restart Home Assistant. If
there is a `rest_command:` line already, only add the part below it.

```yaml
rest_command:
  touchingsounds_presence:
    url: "http://192.168.1.10:8000/api/presence"
    method: post
    content_type: "application/json"
    payload: '{{ {"place": place, "others_home": others_home | bool} | to_json }}'
```

## 2. The automation

Settings → Automations → Create → ⋮ → *Edit in YAML*. Replace `person.you` (three places) and
`person.partner` with your own; add a line for every other person.

```yaml
alias: "TouchingSounds: report where I am"
mode: queued
triggers:
  - trigger: state
    entity_id:
      - person.you
      - person.partner
    to: null
  - trigger: time_pattern
    minutes: "/5"
actions:
  - action: rest_command.touchingsounds_presence
    data:
      place: "{{ states('person.you') }}"
      others_home: >-
        {{ states.person | rejectattr('entity_id', 'eq', 'person.you')
           | selectattr('state', 'eq', 'home') | list | count > 0 }}
```

The five-minute repeat matters: it catches a report that got lost, and after 20 minutes
without one the app says Home Assistant stopped reporting.

## 3. Check
Run the automation once (⋮ → *Run actions*). In TouchingSounds, speakers list → *Settings*,
with one of the two switches on, it should say where Home Assistant thinks you are.

`/api/presence` only answers on the local network, not through Cloudflare.
