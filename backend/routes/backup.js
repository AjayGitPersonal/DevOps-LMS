const express = require('express');
const router = express.Router();
const mongoose = require('mongoose');
const fs = require('fs');
const path = require('path');
const { protect, authorize } = require('../middleware/auth');
router.post('/', protect, authorize('super_admin'), async (req,res) => {
  try {
    const dir=path.join(__dirname,'../backups');
    if (!fs.existsSync(dir)) fs.mkdirSync(dir,{recursive:true});
    const ts=new Date().toISOString().replace(/[:.]/g,'-').slice(0,19);
    const file=path.join(dir,`backup_${ts}.json`);
    const cols=await mongoose.connection.db.listCollections().toArray();
    const backup={createdAt:new Date().toISOString(),createdBy:req.user.id,collections:{}};
    for (const col of cols) { backup.collections[col.name]=await mongoose.connection.db.collection(col.name).find({}).toArray(); }
    fs.writeFileSync(file,JSON.stringify(backup,null,2));
    const size=(fs.statSync(file).size/(1024*1024)).toFixed(2);
    res.json({success:true,message:'Backup created',data:{filename:`backup_${ts}.json`,size:`${size} MB`,createdAt:backup.createdAt,collectionsCount:cols.length}});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/', protect, authorize('super_admin'), async (req,res) => {
  try {
    const dir=path.join(__dirname,'../backups');
    if (!fs.existsSync(dir)) return res.json({success:true,data:[]});
    const files=fs.readdirSync(dir).filter(f=>f.endsWith('.json')).map(f=>{ const s=fs.statSync(path.join(dir,f)); return {filename:f,size:`${(s.size/(1024*1024)).toFixed(2)} MB`,createdAt:s.birthtime}; }).sort((a,b)=>new Date(b.createdAt)-new Date(a.createdAt));
    res.json({success:true,data:files});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.get('/:filename', protect, authorize('super_admin'), async (req,res) => {
  try {
    const f=path.join(__dirname,'../backups',req.params.filename);
    if (!fs.existsSync(f)) return res.status(404).json({success:false,message:'Not found'});
    res.download(f);
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
router.delete('/:filename', protect, authorize('super_admin'), async (req,res) => {
  try {
    const f=path.join(__dirname,'../backups',req.params.filename);
    if (!fs.existsSync(f)) return res.status(404).json({success:false,message:'Not found'});
    fs.unlinkSync(f); res.json({success:true,message:'Deleted'});
  } catch(e){ res.status(500).json({success:false,message:e.message}); }
});
module.exports = router;
