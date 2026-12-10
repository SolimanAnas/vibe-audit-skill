import { supabase } from '@/lib/supabase';

// TODO: add auth
export async function GET() {
  const { data } = await supabase.from('profiles').select('*');
  return Response.json(data);
}
