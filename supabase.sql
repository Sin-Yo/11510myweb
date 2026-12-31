-- CSS 與 JavaScript 小測驗：Supabase 資料庫設定
-- 用法：Supabase 專案 > SQL Editor > 貼上整份內容 > Run（只需執行一次）
-- 注意：本檔含標準答案，不要上傳到 GitHub（已列入 .gitignore）

create table public.quiz_results (
  id          bigint generated always as identity primary key,
  student_id  text        not null unique,   -- 學號（每人限交一次）
  name        text        not null,          -- 姓名
  score       int         not null,          -- 得分
  answers     int[]       not null,          -- 各題作答 0=A 1=B 2=C 3=D
  created_at  timestamptz not null default now()
);

-- 開啟 RLS 且不建立任何 policy：網頁端無法直接讀寫資料表
alter table public.quiz_results enable row level security;
revoke all on public.quiz_results from anon, authenticated;

-- 網頁只能呼叫這個函式：在資料庫端評分並存檔
create or replace function public.submit_quiz(p_student_id text, p_name text, p_answers int[])
returns json
language plpgsql
security definer
set search_path = ''
as $$
declare
  answer_key constant int[] := array[1,2,0,3,1,0,2,3,1,0];
  v_id    text := upper(trim(p_student_id));
  v_name  text := trim(p_name);
  v_wrong int[] := '{}';
  v_score int;
begin
  if coalesce(length(v_id), 0) not between 1 and 20
     or coalesce(length(v_name), 0) not between 1 and 30 then
    raise exception 'INVALID_STUDENT';
  end if;

  if coalesce(array_length(p_answers, 1), 0) <> 10
     or array_position(p_answers, null) is not null
     or not (p_answers <@ array[0,1,2,3]) then
    raise exception 'INVALID_ANSWERS';
  end if;

  for i in 1..10 loop
    if p_answers[i] <> answer_key[i] then
      v_wrong := v_wrong || i;
    end if;
  end loop;
  v_score := (10 - cardinality(v_wrong)) * 10;

  begin
    insert into public.quiz_results (student_id, name, score, answers)
    values (v_id, v_name, v_score, p_answers);
  exception when unique_violation then
    raise exception 'ALREADY_SUBMITTED';
  end;

  return json_build_object('score', v_score, 'wrong', v_wrong);
end;
$$;

revoke execute on function public.submit_quiz(text, text, int[]) from public;
grant execute on function public.submit_quiz(text, text, int[]) to anon;
