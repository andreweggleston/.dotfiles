{
  config,
  pkgs,
  secrets,
  ...
}:
let
  ntfyEndpoint = "${secrets.ntfy.url}/${secrets.ntfy.topic}";

  # usage: ntfy-send <title> <priority> <tags>   (message body on stdin)
  ntfySend = pkgs.writeShellApplication {
    name = "ntfy-send";
    runtimeInputs = [ pkgs.curl ];
    text = ''
      curl -fsS --max-time 30 --retry 3 --retry-delay 10 \
        -H "Title: $1" -H "Priority: $2" -H "Tags: $3" \
        --data-binary @- "${ntfyEndpoint}" > /dev/null
    '';
  };

  # Called by smartd (-M exec) whenever it would otherwise send mail.
  smartdNotify = pkgs.writeShellScript "smartd-ntfy" ''
    printf '%s\n' "''${SMARTD_FULLMESSAGE:-$SMARTD_MESSAGE}" \
      | ${ntfySend}/bin/ntfy-send \
          "nascar SMART: ''${SMARTD_FAILTYPE:-problem} on ''${SMARTD_DEVICE:-unknown}" \
          urgent rotating_light
  '';

  scrubMaxDays = 3;

  poolHealthCheck = pkgs.writeShellApplication {
    name = "zpool-health-check";
    runtimeInputs = [
      config.boot.zfs.package
      pkgs.coreutils
      pkgs.gnused
      ntfySend
    ];
    text = ''
      report=""

      health=$(zpool status -x)
      if [ "$health" != "all pools are healthy" ]; then
        report+="$health"$'\n\n'
      fi

      for pool in $(zpool list -H -o name); do
        since=$(zpool status "$pool" | sed -n 's/.*scrub in progress since //p')
        [ -n "$since" ] || continue
        days=$(( ($(date +%s) - $(date -d "$since" +%s)) / 86400 ))
        if [ "$days" -ge ${toString scrubMaxDays} ]; then
          report+="Scrub of $pool has been running for $days days (since $since)."$'\n'
          report+="$(zpool status "$pool" | sed -n '/scan:/,/config:/p')"$'\n\n'
        fi
      done

      if [ -n "$report" ]; then
        printf '%s' "$report" | ntfy-send "nascar: ZFS pool needs attention" high warning
      fi
    '';
  };
in
{
  services.zfs.zed.settings = {
    ZED_NTFY_URL = secrets.ntfy.url;
    ZED_NTFY_TOPIC = secrets.ntfy.topic;
    # notify for clean scrubs/resilvers (proof that alerting is still working)
    ZED_NOTIFY_VERBOSE = true;
    # At most one notification per hour for the same class of event.
    ZED_NOTIFY_INTERVAL_SECS = 3600;
  };

  services.smartd = {
    enable = true;
    # no mail, only ntfy (below)
    notifications = {
      mail.enable = false;
      wall.enable = false;
      x11.enable = false;
    };
    defaults.autodetected = builtins.concatStringsSep " " [
      "-a" # monitor everything
      "-o on" # automatic offline data collection
      "-S on" # attribute autosave
      # short self-test every Sunday 02:00; long self-test on the 15th at 03:00
      "-s (S/../../7/02|L/../15/./03)"
      "-m <nomailer>"
      "-M exec ${smartdNotify}"
    ];
  };

  # daily reminder if a pool is degraded
  systemd.services.zpool-health-check = {
    description = "Notify via ntfy if a ZFS pool is unhealthy or a scrub is stuck";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${poolHealthCheck}/bin/zpool-health-check";
    };
  };
  systemd.timers.zpool-health-check = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 08:00:00";
      Persistent = true;
    };
  };
}
