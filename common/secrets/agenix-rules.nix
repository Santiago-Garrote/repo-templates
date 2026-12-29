# agenix rules (AGENIX_RULES): every secrets/**/*.age is encrypted to the public keys in recipients.txt.
# `just secrets-edit` / `secrets-add-file` pass a new file's name through SECRET_NAME.
let
  recipients = builtins.filter (s: builtins.isString s && s != "") (
    builtins.split "\n" (builtins.readFile ./recipients.txt)
  );
  walk =
    dir: prefix:
    builtins.concatLists (
      builtins.attrValues (
        builtins.mapAttrs (
          name: type:
          if type == "directory" then
            walk (dir + "/${name}") "${prefix}${name}/"
          else if builtins.match ".*\\.age" name != null then
            [ "${prefix}${name}" ]
          else
            [ ]
        ) (builtins.readDir dir)
      )
    );
  extra = builtins.getEnv "SECRET_NAME";
  names = [ "env.age" ] ++ walk ./. "" ++ (if extra == "" then [ ] else [ extra ]);
in
builtins.listToAttrs (
  map (n: {
    name = n;
    value.publicKeys = recipients;
  }) names
)
