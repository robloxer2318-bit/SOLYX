ALTER POLICY global_chat_read_authenticated
ON public.global_chat_messages
USING (NOT public.solyx_should_hide_global_message(sender_id));
