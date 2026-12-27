-- Application RPCs have explicit grants for their intended roles.
-- Remove implicit PUBLIC EXECUTE inherited by anon and other roles.
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
