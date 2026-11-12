-- supabase_scripts/chat_reply_delete_migration.sql
--
-- Replying to a specific message, and deleting messages, in the
-- parent–teacher chat (lib/screens/shared/chat_room_screen.dart).
--
-- Run once in the Supabase SQL editor. Safe to run again.
--
--  * reply_to    a small copy of the message being replied to
--                ({id, sender_id, kind, preview}), so the quote still shows
--                even if the original is later deleted or scrolled away.
--  * deleted_at  set by "Delete for everyone": the row stays (so both
--                people see "This message was deleted" in place), but its
--                text and file details are cleared.
--  * hidden_for  users who chose "Delete for me": hidden only for them.
--
-- Deleting is an UPDATE, so the other person's open chat updates live
-- through the existing realtime subscription, like read receipts do.

alter table public.messages add column if not exists reply_to   jsonb;
alter table public.messages add column if not exists deleted_at timestamptz;
alter table public.messages add column if not exists hidden_for uuid[] not null default '{}';

-- Is the signed-in user one of the two people in this chat?
create or replace function public._is_chat_member(p_link_id public.messages.link_id%type)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.teacher_links tl
    left join public.children c on c.id = tl.child_id
    where tl.id = p_link_id
      and (tl.teacher_id::text = auth.uid()::text
           or c.parent_id::text = auth.uid()::text)
  );
$$;

-- "Delete for everyone": only the sender, and only their own message.
create or replace function public.delete_message(p_message_id public.messages.id%type)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.messages;
begin
  select * into m from public.messages where id = p_message_id;
  if not found then
    raise exception 'Message not found';
  end if;
  if m.sender_id::text is distinct from auth.uid()::text then
    raise exception 'You can only delete your own messages';
  end if;

  begin
    update public.messages
       set deleted_at = now(),
           body = null,
           media_path = null,
           media_name = null,
           media_mime = null,
           media_size = null,
           duration_ms = null,
           reply_to = null
     where id = p_message_id;
  exception when others then
    -- A table constraint wants content kept (e.g. text must have a body):
    -- still mark it deleted; the app never shows a deleted message's content.
    update public.messages set deleted_at = now() where id = p_message_id;
  end;
end;
$$;

-- "Delete for me": either person, hides it for them only.
create or replace function public.hide_message(p_message_id public.messages.id%type)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.messages;
begin
  select * into m from public.messages where id = p_message_id;
  if not found then
    raise exception 'Message not found';
  end if;
  if not public._is_chat_member(m.link_id) then
    raise exception 'This is not your chat';
  end if;
  update public.messages
     set hidden_for = array_append(hidden_for, auth.uid())
   where id = p_message_id
     and not (auth.uid() = any (hidden_for));
end;
$$;

revoke all on function public._is_chat_member(public.messages.link_id%type) from public;
revoke all on function public.delete_message(public.messages.id%type) from public;
revoke all on function public.hide_message(public.messages.id%type) from public;
grant execute on function public.delete_message(public.messages.id%type) to authenticated;
grant execute on function public.hide_message(public.messages.id%type) to authenticated;
