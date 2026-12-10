import { supabase } from '@/lib/supabase';

export async function PATCH(req: Request, { params }: { params: { id: string } }) {
  const body = await req.json();
  const { data } = await supabase.from('profiles').update({ ...body }).eq('id', params.id).select();
  return Response.json(data);
}
