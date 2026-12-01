-- InfroPay: cancela automaticamente compras sem pagamento após 24 horas.
-- Comprovativos já enviados ficam pendentes para revisão manual, pois podem
-- corresponder a pagamentos efectuados e ainda não verificados.

CREATE EXTENSION IF NOT EXISTS pg_cron;

CREATE OR REPLACE FUNCTION public.cancel_expired_infropay_orders()
RETURNS TABLE(cancelled_sales integer, cancelled_subscription_orders integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.sales
     SET status = 'cancelado',
         updated_at = now()
   WHERE status = 'pendente'
     AND created_at <= now() - interval '24 hours'
     AND COALESCE(receipt_status, 'sem_comprovativo') <> 'enviado';

  GET DIAGNOSTICS cancelled_sales = ROW_COUNT;

  UPDATE public.subscription_orders
     SET status = 'cancelado',
         updated_at = now()
   WHERE status = 'pendente'
     AND created_at <= now() - interval '24 hours'
     AND COALESCE(receipt_status, 'sem_comprovativo') <> 'enviado';

  GET DIAGNOSTICS cancelled_subscription_orders = ROW_COUNT;

  RETURN NEXT;
END;
$$;

REVOKE ALL ON FUNCTION public.cancel_expired_infropay_orders() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_expired_infropay_orders() TO service_role;

DO $$
DECLARE
  jid bigint;
BEGIN
  FOR jid IN
    SELECT jobid FROM cron.job WHERE jobname = 'infropay-cancel-expired-orders'
  LOOP
    PERFORM cron.unschedule(jid);
  END LOOP;
END;
$$;

SELECT cron.schedule(
  'infropay-cancel-expired-orders',
  '*/5 * * * *',
  $$SELECT * FROM public.cancel_expired_infropay_orders();$$
);
