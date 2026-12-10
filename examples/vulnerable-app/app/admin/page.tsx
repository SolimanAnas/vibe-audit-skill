'use client';
import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';

export default function Admin() {
  const router = useRouter();
  const [users, setUsers] = useState([]);
  useEffect(() => {
    if (localStorage.getItem('isAdmin') !== 'true') router.push('/login');
    fetch('/api/admin/users').then((r) => r.json()).then(setUsers);
  }, [router]);
  return <pre>{JSON.stringify(users, null, 2)}</pre>;
}
