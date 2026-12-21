// 동의 화면이 쓰는 Supabase 주소와 공개 키.
// env.local.json의 SUPABASE_URL, SUPABASE_ANON_KEY(publishable 키)와 같은 값을 넣는다.
// 둘 다 앱 안에도 들어 있는 공개용 값이라 여기 올려도 된다. (service_role · secret 키는 절대 넣지 않는다)
window.JUST_BOARD = {
  supabaseUrl: 'https://xxxx.supabase.co',
  supabaseKey: 'sb_publishable_...',
};
