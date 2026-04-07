const mongoose = require('mongoose');
const ArticleSchema = new mongoose.Schema({
  title:{type:String,required:true,trim:true,maxlength:200},
  content:{type:String,required:true}, category:{type:String,default:'General'},
  tags:[{type:String}], author:{type:mongoose.Schema.Types.ObjectId,ref:'User',required:true},
  status:{type:String,enum:['draft','published'],default:'draft'},
  createdAt:{type:Date,default:Date.now}, updatedAt:{type:Date,default:Date.now}
});
ArticleSchema.pre('save', function(){ this.updatedAt=Date.now(); });
module.exports = mongoose.model('Article', ArticleSchema);
